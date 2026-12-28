"""Tests for the cleaning helpers in scripts/02_load.py."""
import importlib.util
from pathlib import Path

import pandas as pd
import pytest

# The file name starts with a digit, so a normal import doesn't work.
LOAD_PATH = Path(__file__).resolve().parent.parent / "scripts" / "02_load.py"
spec = importlib.util.spec_from_file_location("load", LOAD_PATH)
load = importlib.util.module_from_spec(spec)
spec.loader.exec_module(load)


def test_dates_become_iso_format():
    out = load.convert(pd.Series(["14-FEB-2025"]), "date", "test")
    assert out.iloc[0] == "2025-02-14"


def test_blank_values_stay_missing():
    out = load.convert(pd.Series(["100.5", None]), "real", "test")
    assert out.iloc[0] == 100.5
    assert pd.isna(out.iloc[1])


def test_bad_value_stops_the_load():
    with pytest.raises(ValueError, match="failed to convert"):
        load.convert(pd.Series(["not a number"]), "real", "test")


def test_namibia_and_na_text_are_not_read_as_missing(tmp_path):
    path = tmp_path / "CUSTODIAN.tsv"
    path.write_text(
        "FUND_ID\tCUSTODIAN_LEI\tCOUNTRY\tSTATE\nF1\tN/A\tNA\t\n",
        encoding="utf-8",
    )
    row = load.load_file(path, "CUSTODIAN", "2025q1").iloc[0]
    assert row["QUARTER"] == "2025q1"
    assert row["COUNTRY"] == "NA"
    assert row["CUSTODIAN_LEI"] == "N/A"
    assert pd.isna(row["STATE"])
