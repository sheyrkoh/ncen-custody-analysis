"""Load the N-CEN tables from every quarter into data/ncen.db.

Run from anywhere:  python scripts/02_load.py

Each run drops and reloads the four raw tables, so running it twice
gives the same database. Other tables in ncen.db are left alone.
"""

import sqlite3
import time
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "data" / "raw"
DB = ROOT / "data" / "ncen.db"

TABLES = ["SUBMISSION", "REGISTRANT", "FUND_REPORTED_INFO", "CUSTODIAN"]

# Columns to convert from text. Everything else stays as filed (TEXT).
CONVERSIONS = {
    "SUBMISSION": {
        "FILING_DATE": "date",
        "REPORT_ENDING_PERIOD": "date",
        "DATE_SIGNED": "date",
    },
    "REGISTRANT": {
        "TOTAL_SERIES": "int",
    },
    "FUND_REPORTED_INFO": {
        "MONTHLY_AVG_NET_ASSETS": "real",
        "DAILY_AVG_NET_ASSETS": "real",
    },
    "CUSTODIAN": {},
}
SQL_TYPES = {"date": "TEXT", "int": "INTEGER", "real": "REAL"}


def convert(values, kind, label):
    """Convert one column and stop if any filled-in value fails to parse."""
    if kind == "date":
        # 14-FEB-2025 -> 2025-02-14
        parsed = pd.to_datetime(values.str.title(), format="%d-%b-%Y", errors="coerce")
        out = parsed.dt.strftime("%Y-%m-%d")
    elif kind == "int":
        out = pd.to_numeric(values, errors="coerce").astype("Int64")
    elif kind == "real":
        out = pd.to_numeric(values, errors="coerce")
    else:
        raise ValueError(f"Unknown conversion {kind!r}")

    lost = values.notna() & out.isna()
    if lost.any():
        examples = list(values[lost].unique()[:5])
        raise ValueError(f"{label}: {lost.sum()} values failed to convert to {kind}, e.g. {examples}")
    return out


def count_lines(path):
    """Data rows in the file: all lines minus the header."""
    with open(path, encoding="utf-8-sig") as f:
        return sum(1 for _ in f) - 1


def load_file(path, table, quarter):
    df = pd.read_csv(
        path,
        sep="\t",
        dtype=str,
        encoding="utf-8-sig",
        keep_default_na=False,  # don't treat 'NA' (Namibia) or 'N/A' as missing
        na_values=[""],         # only empty fields are missing
    )
    for col, kind in CONVERSIONS[table].items():
        df[col] = convert(df[col], kind, f"{quarter} {table}.{col}")
    df.insert(0, "QUARTER", quarter)
    return df


def main():
    start = time.time()
    quarters = sorted(p.name for p in RAW.iterdir() if p.is_dir() and p.name != "zips")
    print(f"Loading {len(quarters)} quarters ({quarters[0]} to {quarters[-1]}) into {DB}")

    con = sqlite3.connect(DB)
    for table in TABLES:
        con.execute(f"DROP TABLE IF EXISTS {table}")
    con.commit()

    warnings = []
    for quarter in quarters:
        counts = []
        for table in TABLES:
            path = RAW / quarter / f"{table}.tsv"
            df = load_file(path, table, quarter)

            expected = count_lines(path)
            if len(df) != expected:
                warnings.append(f"{quarter} {table}: read {len(df):,} rows but file has {expected:,} lines")

            dtypes = {col: SQL_TYPES[kind] for col, kind in CONVERSIONS[table].items()}
            df.to_sql(table, con, if_exists="append", index=False, dtype=dtypes)
            counts.append(f"{table} {len(df):,}")
        con.commit()
        print(f"  {quarter}: " + ", ".join(counts))

    print("\nTotal rows:")
    for table in TABLES:
        n = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        print(f"  {table}: {n:,}")
    con.close()

    if warnings:
        print("\nRow count warnings (check these):")
        for w in warnings:
            print("  " + w)
    else:
        print("\nEvery file's row count matches its line count.")
    print(f"Done in {time.time() - start:.0f} seconds.")


if __name__ == "__main__":
    main()