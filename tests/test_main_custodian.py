"""Tests for the Phase 4 SQL that assigns each fund its main custodian.

Each test puts a few made-up filings into an in-memory SQLite database, runs
the real files sql/01 to sql/03 on it, and checks primary_custodians.
"""
import sqlite3
from pathlib import Path

import pytest

SQL_DIR = Path(__file__).resolve().parent.parent / "sql"
SQL_FILES = ["01_clean_filings.sql", "02_custodian_map.sql", "03_primary_custodians.sql"]

BANK = "Bank - section 17(f)(1) (15 U.S.C. 80a-17(f)(1))"
SELF = "Self - rule 17f-2"
FOREIGN = "Foreign custodian - rule 17f-5"
FUTURES = "Futures commission merchants - rule 17f-6"

BNY = "The Bank of New York Mellon"
JPMORGAN = "JPMorgan Chase Bank, N.A."
STATE_STREET = "State Street Bank and Trust Company"
SCHWAB = "Charles Schwab & Co., Inc."

# Only the columns that the Phase 4 SQL reads.
TABLES = """
CREATE TABLE SUBMISSION (
    ACCESSION_NUMBER TEXT, CIK TEXT, SUBMISSION_TYPE TEXT,
    FILING_DATE TEXT, REPORT_ENDING_PERIOD TEXT
);
CREATE TABLE REGISTRANT (
    ACCESSION_NUMBER TEXT, REGISTRANT_NAME TEXT, INVESTMENT_COMPANY_TYPE TEXT
);
CREATE TABLE FUND_REPORTED_INFO (
    ACCESSION_NUMBER TEXT, FUND_ID TEXT, SERIES_ID TEXT, FUND_NAME TEXT,
    MONTHLY_AVG_NET_ASSETS REAL, DAILY_AVG_NET_ASSETS REAL,
    IS_ETF TEXT, IS_INDEX TEXT, IS_MONEY_MARKET TEXT, IS_FUND_OF_FUND TEXT,
    IS_MASTER_FEEDER TEXT, IS_INTERVAL TEXT, IS_TARGET_DATE TEXT,
    IS_MULTI_INVERSE_INDEX TEXT, HAS_CUSTODIAN_HIRED_FIRED_MI TEXT
);
CREATE TABLE CUSTODIAN (
    FUND_ID TEXT, CUSTODIAN_NAME TEXT, CUSTODIAN_LEI TEXT,
    IS_SUB_CUSTODIAN TEXT, CUSTODY_TYPE TEXT
);
"""


@pytest.fixture
def con():
    con = sqlite3.connect(":memory:")
    con.executescript(TABLES)
    yield con
    con.close()


def add_filing(con, accession, custodians, form="N-CEN", filed="2025-02-13", cik="0000000001"):
    """Add one filing for fund S1, with (name, custody type, sub-custodian flag) rows."""
    con.execute(
        "INSERT INTO SUBMISSION VALUES (?, ?, ?, ?, '2024-11-30')", (accession, cik, form, filed)
    )
    con.execute("INSERT INTO REGISTRANT VALUES (?, 'Test Trust', 'N-1A')", (accession,))
    con.execute(
        "INSERT INTO FUND_REPORTED_INFO (ACCESSION_NUMBER, FUND_ID, SERIES_ID, MONTHLY_AVG_NET_ASSETS)"
        " VALUES (?, ?, 'S1', 100)",
        (accession, accession),
    )
    con.executemany(
        "INSERT INTO CUSTODIAN VALUES (?, ?, 'N/A', ?, ?)",
        [(accession, name, sub, custody_type) for name, custody_type, sub in custodians],
    )


def assign(con):
    """Run the Phase 4 SQL. Returns ({group: weight}, rule) for the one fund."""
    for name in SQL_FILES:
        con.executescript((SQL_DIR / name).read_text(encoding="utf-8-sig"))
    rows = con.execute("SELECT custodian_group, weight, assign_rule FROM primary_custodians").fetchall()
    rules = {rule for _, _, rule in rows}
    assert len(rules) == 1
    return {group: weight for group, weight, _ in rows}, rules.pop()


def test_only_the_main_bank_is_picked(con):
    # Sub-custodians are marked Y. Futures brokers are marked N but aren't main custodians.
    add_filing(con, "A1", [
        (STATE_STREET, BANK, "N"),
        ("Local Bank", FOREIGN, "Y"),
        (JPMORGAN, BANK, "Y"),
        ("Futures Broker", FUTURES, "N"),
    ])
    assert assign(con) == ({"State Street": 1.0}, "single")


def test_self_custodied_bny_fund_is_kept(con):
    # A filter on Bank alone would drop BNY's own funds
    add_filing(con, "A1", [(BNY, SELF, "N")])
    assert assign(con) == ({"BNY": 1.0}, "single")


def test_two_banks_are_split_equally(con):
    add_filing(con, "A1", [(JPMORGAN, BANK, "N"), (STATE_STREET, BANK, "N")])
    assert assign(con) == ({"JPMorgan": 0.5, "State Street": 0.5}, "equal_split")


def test_same_bank_listed_twice_counts_once(con):
    # For example BNY SA/NV, listed once per European country
    add_filing(con, "A1", [(BNY, BANK, "N"), (BNY + " SA/NV", BANK, "N"), (BNY + " SA/NV", BANK, "N")])
    assert assign(con) == ({"BNY": 1.0}, "single")


def test_bank_is_preferred_over_broker(con):
    add_filing(con, "A1", [(JPMORGAN, BANK, "N"), (SCHWAB, BANK, "N")])
    assert assign(con) == ({"JPMorgan": 1.0}, "bank_preferred")


def test_blackrock_liquidity_funds_override(con):
    add_filing(con, "A1", [(BNY, BANK, "N"), (JPMORGAN, BANK, "N")], cik="0000097098")
    assert assign(con) == ({"JPMorgan": 1.0}, "override")


def test_fund_with_no_candidate_is_kept(con):
    add_filing(con, "A1", [("Futures Broker", FUTURES, "N")])
    assert assign(con) == ({"None identified": 1.0}, "none")


def test_amendment_replaces_the_original_filing(con):
    add_filing(con, "A1", [(BNY, BANK, "N")])
    add_filing(con, "A2", [(STATE_STREET, BANK, "N")], form="N-CEN/A", filed="2025-02-14")
    assert assign(con) == ({"State Street": 1.0}, "single")
