# US fund custody market share from SEC Form N-CEN data

[![tests](https://github.com/sheyrkoh/ncen-custody-analysis/actions/workflows/tests.yml/badge.svg)](https://github.com/sheyrkoh/ncen-custody-analysis/actions/workflows/tests.yml)

**Status: in progress.** The data is downloaded, loaded into SQLite, checked and cleaned (phases 0 to 4), giving 103,742 fund-years, each with its main custodian where the filing names one. The market share analysis is next, so there are no results yet.

## What this project asks

Every US registered fund (mutual funds, ETFs, money market funds and closed-end funds) files Form N-CEN with the SEC once a year. Among other things, the form names the fund's custodian, the bank that holds its assets, and reports the fund's average net assets. Using every N-CEN filing the SEC has published, this project measures:

1. Each custodian's share of US registered funds, by number of funds and by net assets, each year.
2. How those shares have changed since 2019.
3. Which funds switched main custodian, and who won and lost from those switches.
4. Whether shares differ by fund type (ETF, money market, index and so on) or by fund size.

The custodians include BNY, State Street, JPMorgan, Citi, Brown Brothers Harriman, Northern Trust, U.S. Bank and UMB.

This measures share of US registered fund assets. It is not the same as a bank's total assets under custody, which also include pension funds, insurers, non-US funds and much more.

## Data

Source: the SEC's [Form N-CEN Data Sets](https://www.sec.gov/data-research/sec-markets-data/form-n-cen-data-sets), one zip per quarter. Column definitions are in the [SEC readme](https://www.sec.gov/files/ncen_readme.pdf).

The project uses all 33 quarters published so far, 2018 Q3 to 2026 Q3 (filings submitted from September 2018 to September 2026), and four of the tables in each zip:

| Table | One row is | Rows loaded |
|---|---|---|
| SUBMISSION | One filing | 29,028 |
| REGISTRANT | The fund company behind a filing | 29,028 |
| FUND_REPORTED_INFO | One fund in one filing, with its net assets and fund type flags | 118,097 |
| CUSTODIAN | One custodian listed by one fund in one filing | 1,598,109 |

SUBMISSION and REGISTRANT link one to one on ACCESSION_NUMBER, each filing covers one or more funds, and each fund lists its custodians (joined on FUND_ID). Every column, quirk and check is written up in [notes/data_dictionary.md](notes/data_dictionary.md).

## What I've learned about the data so far

**Finding a fund's main custodian isn't a simple filter.** Funds list every custodian involved in holding their assets. Most rows are foreign sub-custodians, one for each country the fund invests in, which is why there are about 13 custodian rows per fund. Depositories and futures brokers are listed too, and many of them are marked "not a sub-custodian", so that flag alone doesn't identify the main custodian. The rule is: not a sub-custodian, and custody type "Bank" (section 17(f)(1)) or "Self" (rule 17f-2). The Self type matters because BNY lists itself that way for its own funds, so filtering on Bank alone would quietly drop them. For 2019 to 2025, 1.5% of fund-years (0.4% of assets) have no custodian that fits the rule. They are kept and labelled "None identified".

**Some funds list more than one main custodian.** Some are genuine splits between banks, such as T. Rowe Price funds listing both JPMorgan and State Street. The form doesn't say how the assets are divided, so each bank gets an equal share of the fund. This applies to about 2% of fund-years and of assets. Others list a bank alongside a non-bank, such as a transfer agent or a broker, and there the bank gets the whole fund. One fund family, BlackRock Liquidity Funds, is assigned to JPMorgan because its own documents name JPMorgan as the main custodian.

**Bank names are messy, and LEIs can be wrong.** In 2025 Q1 alone, State Street appears under 7 spellings and BNY under 5. The first plan was to match banks on their Legal Entity Identifier (LEI), with the name as a fallback. But some filings give the wrong LEI, for example Deutsche Bundesbank's next to a BNY name. In the 8 cases where the name and LEI pointed to different groups, the name was right every time. So names are matched first, and an LEI is only used when the name matches nothing. Custodians matching neither hold about 0.7% of assets and are grouped as Other.

**Amendments repeat whole filings.** An N-CEN/A repeats the original, and can arrive in a later quarter, so duplicates are removed across all quarters. That takes 118,097 fund rows down to 103,742, one per fund per report year, keeping the latest version.

**Not every year is complete.**

| Report year | Distinct funds | Note |
|---|---|---|
| 2018 | 10,098 | Partial: about 21% fewer funds than 2019, probably because early 2018 year ends weren't yet required to file |
| 2019 to 2024 | 12,454 to 13,037 | Used for the trend |
| 2025 | 12,834 | Missing some filings, see below |
| 2026 | 4,137 | Incomplete, left out |

**2025 is missing some large filings.** The SEC says its data sets don't yet include filings made in N-CEN schema version 3.1. In the data, 61 fund companies filed in 2023 and 2024 and then disappeared in 2025 without saying it was their last filing, against 14 to 33 a year before that. Together they held about $0.8tn in 2024 (over 2% of assets). The largest are four Capital Group American Funds worth $577bn, which file every year in Q4 and are missing from 2025 Q4. Their custodians were mainly State Street and JPMorgan, so taken at face value 2025 would understate those two banks' asset share. How to handle 2025 (end the trend at 2024, flag 2025 as provisional, or carry forward 2024 custodians) is still to be decided.

**Smaller traps.** Missing values come as placeholder text as well as blanks ("N/A" for LEIs, "XX" for country). Namibia's country code "NA" gets read as missing by pandas unless you turn that off. The fund type flags are "Y" or empty rather than Y/N.

## Method

| Phase | What it does | Status |
|---|---|---|
| 0. Setup | Repo, virtual environment, folder structure | Done |
| 1. Explore | Profile one quarter (2025 Q1) in pandas and SQL, write the data dictionary | Done |
| 2. Download | `scripts/01_download.py` downloads and extracts every quarter | Done |
| 3. Load and check | `scripts/02_load.py` loads all quarters into SQLite; `sql/00_load_checks.sql` checks keys, nulls, coverage and gaps | Done |
| 4. Clean | `sql/01` to `sql/03` keep one filing per fund per year, map custodian names to bank groups and assign each fund its main custodian | Done |
| 5. Analyse in SQL | Market share, rankings, concentration (top 4 share and HHI), switching, segments | Next |
| 6. Charts | Run the SQL from a notebook and chart the results | |
| 7. Write-up | Findings and limitations in this README | |

## Tests

Every push to `main` runs a linter (`ruff`) and 12 tests (`pytest`) on GitHub Actions. Eight of them put made-up filings into a temporary database, run the real SQL files on it and check which custodian comes out, for example that a fund with two banks is split equally and that BNY's own funds are kept. The other four check date conversion and missing values in `scripts/02_load.py`. None of them need the full database.

## Known limitations so far

- The data is as filed, so it includes amendments, typos and inconsistent names.
- 2025 is missing some filings (see above).
- A small number of filings list funds but contain no fund data, between 0.5% and 3.6% of funds a year. The cause is unknown.
- Funds have different financial year ends. "Report year 2024" means funds whose year ended in 2024, so the years don't line up exactly with calendar years.
- Funds of funds and master-feeder structures count some assets twice, roughly 9% of assets in 2025 Q1.
- The equal split between two banks is an assumption, because the form doesn't give the real one.
- The BlackRock Liquidity Funds assignment relies on a 2017 document and is assumed not to have changed since.
- Only US registered funds are covered.

## Repo layout

```
ncen-custody-analysis/
  .github/workflows/tests.yml  # runs the linter and tests on every push
  data/                      # not in the repo (see .gitignore)
    raw/zips/                # downloaded zips
    raw/<quarter>/           # extracted files, e.g. raw/2025q1/
    ncen.db                  # SQLite database
  scripts/
    01_download.py           # download and extract every quarter
    02_load.py               # load the four tables into data/ncen.db
  sql/
    00_explore_2025q1.sql    # phase 1 exploration, with results in comments
    00_load_checks.sql       # phase 3 checks across all quarters
    00_dedupe_checks.sql     # checks behind 01
    00_custodian_map_checks.sql      # checks behind 02
    00_primary_custodian_checks.sql  # checks behind 03
    01_clean_filings.sql     # one filing per fund per report year
    02_custodian_map.sql     # custodian names and LEIs to bank groups
    03_primary_custodians.sql  # main custodian for each fund and year
  tests/
    test_load.py             # date conversion and missing values
    test_main_custodian.py   # the custodian rules, run on made-up filings
  notebooks/
    01_explore.ipynb         # first look at 2025 Q1 in pandas
    02_load_checks.ipynb     # column headers and types across quarters
  notes/
    data_dictionary.md       # tables, columns, quirks and cleaning rules
  figures/                   # charts (to come)
```

## Running it yourself

Tested on Windows with Python 3.12.

```powershell
git clone https://github.com/sheyrkoh/ncen-custody-analysis.git
cd ncen-custody-analysis
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt

# The SEC asks automated requests to identify themselves with a name and email.
setx SEC_USER_AGENT "Your Name your.email@example.com"
# Open a new terminal (and reactivate the venv) so the variable is picked up.

python scripts/01_download.py   # downloads about 300 MB of zips into data/raw/
python scripts/02_load.py       # builds data/ncen.db in under a minute
```

On macOS or Linux, use `source .venv/bin/activate` and `export SEC_USER_AGENT="Your Name your.email@example.com"` instead.

The download script currently extracts every table in each zip, about 3.6 GB in total. Only the four tables above are used (about 0.3 GB), so the rest can be deleted, since the zips are kept.

After loading, open `data/ncen.db` in DB Browser for SQLite (or any SQLite client) and run these in order:

1. `sql/01_clean_filings.sql`
2. `sql/02_custodian_map.sql`
3. `sql/03_primary_custodians.sql`

The files starting `00_` are checks and exploration, and aren't needed to build the tables.

To run the tests:

```powershell
pip install pytest ruff
ruff check scripts tests
pytest -v
```
