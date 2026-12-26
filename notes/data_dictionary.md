# Data dictionary

Source: SEC Form N-CEN data sets, one zip per quarter, published at
https://www.sec.gov/data-research/sec-markets-data/form-n-cen-data-sets.
Full column definitions are in the SEC readme (`ncen_readme.htm` in each zip).

Column notes below were first checked on the 2025 Q1 file (filings submitted
January to March 2025); numbers in brackets are from that quarter unless they
say otherwise. The keys, links, coverage and loading notes were rechecked on
all 33 quarters (2018 Q3 to 2026 Q3) in Phase 3 (`sql/00_load_checks.sql`).
The cleaned tables and the rules behind them are from Phase 4, near the end
of this file.

## How the tables link

A filing (SUBMISSION) is made by one fund company (REGISTRANT) and covers one
or more funds (FUND_REPORTED_INFO). Each fund lists its custodians (CUSTODIAN).

```
SUBMISSION  --ACCESSION_NUMBER--  REGISTRANT        (one to one)
SUBMISSION  --ACCESSION_NUMBER--  FUND_REPORTED_INFO (one to many)
FUND_REPORTED_INFO  --FUND_ID--   CUSTODIAN          (one to many)
```

Across all 33 quarters: SUBMISSION and REGISTRANT match exactly one to one
(29,028 filings), ACCESSION_NUMBER and FUND_ID are unique, no filing appears in
more than one quarter's file, and there are no orphans (every fund row has a
filing, every custodian row has a fund).

The cleaned tables (Phase 4) link like this:

```
clean_filings      --fund_key + report_year--  primary_custodians  (one to many, weights sum to 1)
clean_filings      --FUND_ID--                 CUSTODIAN           (one to many)
CUSTODIAN          --name + LEI--              custodian_map       (many to one)
```

## The loaded database (`data/ncen.db`)

Built by `scripts/02_load.py`, which drops and reloads the four raw tables on
every run (about 40 seconds). The Phase 4 tables are then built by running
`sql/01_clean_filings.sql`, `sql/02_custodian_map.sql` and
`sql/03_primary_custodians.sql`, in that order.

| Table | Rows (all quarters) |
|---|---|
| SUBMISSION | 29,028 |
| REGISTRANT | 29,028 |
| FUND_REPORTED_INFO | 118,097 |
| CUSTODIAN | 1,598,109 |

- Same table and column names as the SEC files, plus a `QUARTER` column
  (e.g. `2025q1`) for the file each row came from. Every quarter has the same
  columns in the same order.
- Every column is TEXT except these, which are converted on load (the script
  stops if any value fails to convert):

| Table | Column | Stored as |
|---|---|---|
| SUBMISSION | FILING_DATE, REPORT_ENDING_PERIOD, DATE_SIGNED | ISO date text, e.g. `2025-02-14` |
| REGISTRANT | TOTAL_SERIES | INTEGER |
| FUND_REPORTED_INFO | MONTHLY_AVG_NET_ASSETS, DAILY_AVG_NET_ASSETS | REAL |

- IDs such as CIK stay text, so leading zeros are kept.
- Indexes: ACCESSION_NUMBER in SUBMISSION, REGISTRANT and FUND_REPORTED_INFO;
  FUND_ID in FUND_REPORTED_INFO and CUSTODIAN; SERIES_ID in FUND_REPORTED_INFO.
  Not unique.
- Only the four tables we use are kept extracted in `data/raw/<quarter>/`. The
  zips in `data/raw/zips/` hold every other table if we need one later.

## SUBMISSION

**One row is:** one filing.
**Key:** ACCESSION_NUMBER (unique, 1,956 rows).

| Column | Meaning | Notes |
|---|---|---|
| ACCESSION_NUMBER | EDGAR's ID for the filing, e.g. `0001752724-25-022790` | The first part identifies who submitted it (often a filing agent), not the fund. A fund can change filing agent, so accession numbers only show order within the same agent |
| SUBMISSION_TYPE | N-CEN (original) or N-CEN/A (amendment) | 1,876 N-CEN, 80 N-CEN/A |
| CIK | The fund company's SEC ID | Text with leading zeros, keep as text |
| FILING_DATE | Date the filing was submitted | `14-FEB-2025` in the file, `2025-02-14` in ncen.db. All quarters: 2018-09-07 to 2026-09-29 |
| REPORT_ENDING_PERIOD | End of the fund company's financial year that the filing covers | Defines the "report year". All quarters: 2018-02-28 to 2026-08-24 |

No nulls in ACCESSION_NUMBER, CIK, SUBMISSION_TYPE, FILING_DATE or
REPORT_ENDING_PERIOD in any quarter.

## REGISTRANT

**One row is:** the fund company behind one filing (a trust or corporation
that can hold many funds).
**Key:** ACCESSION_NUMBER (one to one with SUBMISSION, same 1,956 values).

| Column | Meaning | Notes |
|---|---|---|
| REGISTRANT_NAME | Name of the fund company | e.g. BNY Mellon Strategic Funds, Inc. |
| CIK | Fund company's SEC ID | Same as in SUBMISSION |
| INVESTMENT_COMPANY_TYPE | The SEC form the company registers on | See below. Can be wrong |
| TOTAL_SERIES | Number of funds (series) the company reports | |
| IS_LAST_FILING | Y if this is the company's final N-CEN | Y/N |

INVESTMENT_COMPANY_TYPE values:

| Value | What it is | Filings | Has fund rows? |
|---|---|---|---|
| N-1A | Open-end funds: mutual funds, money market funds, most ETFs | 896 | 873 yes, 23 no |
| N-2 | Closed-end funds, including interval funds and BDCs | 361 | Yes |
| N-3 | Insurance separate accounts set up as management companies | 3 | Yes |
| N-4 | Insurance separate accounts (UITs) behind variable annuities | 417 | No |
| N-6 | Insurance separate accounts (UITs) behind variable life policies | 240 | No |
| S-6 | Other unit investment trusts | 39 | No |

Our market is N-1A, N-2 and N-3. N-4, N-6 and S-6 filings have no fund rows
in any quarter (confirmed in Phase 4), and the insurance accounts mostly
invest in funds that file their own N-CEN.

**INVESTMENT_COMPANY_TYPE can be wrong.** Barings Global Short Duration High
Yield Fund, a listed closed-end fund, filed as N-1A in 2023, 2024 and 2025.
Don't rely on this column alone to split funds by type.

**Some filings list series but have no fund rows.** Across all years, N-1A,
N-2 and N-3 filings with TOTAL_SERIES above 0 and no fund rows (filings /
series reported, by report year):

| 2018 | 2019 | 2020 | 2021 | 2022 | 2023 | 2024 | 2025 |
|---|---|---|---|---|---|---|---|
| 14 / 55 | 44 / 179 | 32 / 339 | 19 / 109 | 24 / 127 | 14 / 127 | 24 / 469 | 15 / 166 |

Only 3 of these are covered by another filing from the same company for the
same period, so the funds are genuinely missing from those years (0.5 to
3.6% of funds by count, highest in 2024; assets unknown because there are no
fund rows). Cause unknown. Example: ETF Series Solutions, 53 series, in
2025 Q1. Treat as a limitation.

## FUND_REPORTED_INFO

**One row is:** one fund (series) in one filing.
**Key:** FUND_ID (unique, 6,881 rows from 1,237 filings; 118,097 across all
quarters).

The same fund appears more than once if its filing was amended. Example:
BNY Mellon Global Stock Fund (series S000015656) appears in an N-CEN filed
13 Feb 2025 and an N-CEN/A filed 14 Feb 2025 for the same year end.

| Column | Meaning | Notes |
|---|---|---|
| FUND_ID | ID for a fund within a filing | Accession number, CIK and series ID joined with `_`. For funds with no series ID it's just `accession_CIK` |
| ACCESSION_NUMBER | The filing the row came from | Joins to SUBMISSION and REGISTRANT |
| SERIES_ID | The fund's permanent SEC ID, e.g. `S000015656` | Stays the same across years and filings. **Empty for standalone funds**, see below |
| FUND_NAME | Fund name | Name searches catch unrelated funds, e.g. "BNY" also matches Nationwide funds that BNY sub-advises |
| MONTHLY_AVG_NET_ASSETS | Average net assets over the year, for most funds | Missing for 129 funds (mostly money market funds) |
| DAILY_AVG_NET_ASSETS | Average net assets, for money market funds | Most other funds leave it empty, 1,027 put 0 |
| IS_MONEY_MARKET | Money market fund | 131 funds |
| IS_ETF | Exchange-traded fund | |
| IS_INDEX | Index fund | |
| IS_MULTI_INVERSE_INDEX | Aims for a multiple or the inverse of an index's return (leveraged and inverse funds) | |
| IS_INTERVAL | Interval fund (closed-end fund that buys back shares at set times) | |
| IS_FUND_OF_FUND | Invests in other funds | 892 funds, about $1.1tn. Double counting risk |
| IS_MASTER_FEEDER | Part of a master-feeder structure | 166 funds, about $0.48tn. Doesn't say which is master and which is feeder (see MASTER_FUNDS and FEEDER_FUNDS tables). Double counting risk |
| IS_TARGET_DATE | Target date fund | |
| IS_UNDERLYING_FUND | Underlying fund of a variable annuity or life insurance product | |
| IS_FUND_TYPE_NA | None of the fund types apply | |
| HAS_CUSTODIAN_HIRED_FIRED_MI | Whether the fund hired or fired a custodian during the year | Y/N, filled for every form including closed-end (only 181 N-2 rows blank). 'Y' for about 17% of fund rows each year, far more than main custodian switches, so it probably counts sub-custodian changes too. **To check in the readme:** exact wording, and what MI means |
| HAS_CUSTODIAN_HIRED_FIRED_CE | As above | **Empty in every row of every quarter.** Ignore it |

**SERIES_ID is empty for standalone funds** (6,149 rows across all quarters):
6,144 of 6,151 closed-end (N-2) fund rows, and 5 N-1A rows (two 2018
Oppenheimer funds and the Barings fund above). No filing has more than one
fund row without a series ID, so "series ID, otherwise the registrant's CIK"
identifies every fund uniquely.

**The fund type flags are 'Y' or empty, never 'N'.** `= 'N'` and `<> 'Y'` both
return nothing. Use `IS NULL` or `COALESCE(flag, 'N')`.

Net assets in 2025 Q1 by form: N-1A $17.6tn monthly plus $3.0tn daily,
N-2 $0.20tn, N-3 $0.26tn monthly plus $0.01tn daily. No fund has a positive
value in both asset columns.

## CUSTODIAN

**One row is:** one custodian listed by one fund in one filing. Most rows are
foreign sub-custodians, one per country the fund invests in.
**Key:** none. Joins to FUND_REPORTED_INFO on FUND_ID. 86,839 rows, about
12.6 per fund (1,598,109 across all quarters, FUND_ID never empty).

| Column | Meaning | Notes |
|---|---|---|
| FUND_ID | The fund this custodian belongs to | |
| SOURCE | Which part of the form the row came from (`Part C` or `Part D`) | **To check in the readme** what Part D covers |
| CUSTODIAN_NAME | Custodian's name as typed by the filer | Many spellings per bank, often with stray spaces at either end (U.S. Bank has 37 spellings on its main LEI). One row is `N/A` |
| CUSTODIAN_LEI | Legal Entity Identifier, 20 characters | `N/A` in 8,645 rows. **Can be wrong as well as missing**, see the custodian map below. Branches share the parent's LEI, subsidiaries have their own, so a bank group can have several |
| STATE | US state | Empty in 77,894 rows, because most custodians are foreign |
| COUNTRY | Two-letter country code | `NA` is Namibia (225 rows), not missing. `XX` means unknown |
| IS_AFFILIATED | Y if the custodian belongs to the same group as the fund or its manager | Y/N. e.g. BNY for BNY's own funds |
| IS_SUB_CUSTODIAN | Y if it holds assets on behalf of the main custodian | Y/N. 'N' does not mean main custodian (see custody types) |
| CUSTODY_TYPE | The legal basis for the custody arrangement | Stored as text, e.g. `Bank - section 17(f)(1) (15 U.S.C. 80a-17(f)(1))`, not as a number |
| OTHER_CUSTODIAN_DESC | Description when the custody type is Other | Filled in only 82 rows |

**One custodian can be listed several times by the same fund.** Vanguard
Growth Index Fund and Value Index Fund list BNY SA/NV once per European
country (Netherlands, Germany, Belgium, France, Italy), each marked Bank and
not a sub-custodian. Summing assets over custodian rows counts such a fund
five or more times. Always reduce to distinct custodian groups per fund-year
first.

## Custody types

8 of the 9 types in the readme appear (insurance company sponsor, rule 26a-2,
does not). Counts are rows marked not a sub-custodian (N) and sub-custodian (Y).

| Custody type | N | Y | Can be a main custodian? |
|---|---|---|---|
| Bank, section 17(f)(1) | 6,800 | 566 | Yes, when not a sub-custodian |
| Self, rule 17f-2 | 326 | 1 | Yes. BNY's own funds list BNY this way, so it can't be dropped |
| Foreign custodian, rule 17f-5 | 85 | 74,293 | Almost never. The global network of local banks |
| Foreign securities depository, rule 17f-7 | 93 | 3,006 | No. Settlement systems like Euroclear |
| Securities depository, rule 17f-4 | 109 | 119 | No. US settlement system (DTC) |
| Futures commission merchants, rule 17f-6 | 669 | 728 | No. Brokers holding futures margin |
| Other | 17 | 24 | Unclear, small |
| Member national securities exchange, rule 17f-1 | 3 | 0 | No, tiny |

## Coverage by report year

All quarters, counting fund rows from N-1A, N-2 and N-3 filings. Distinct
funds use "series ID, otherwise CIK".

| Report year | Fund rows | Originals | Amendments | Distinct funds | Fund companies |
|---|---|---|---|---|---|
| 2018 | 14,568 | 10,085 | 4,483 | 10,098 | 1,772 |
| 2019 | 14,989 | 12,836 | 2,153 | 12,794 | 2,135 |
| 2020 | 13,821 | 12,500 | 1,321 | 12,454 | 2,081 |
| 2021 | 13,672 | 12,620 | 1,052 | 12,604 | 2,072 |
| 2022 | 14,203 | 12,932 | 1,271 | 12,882 | 2,056 |
| 2023 | 14,422 | 12,923 | 1,499 | 12,902 | 2,041 |
| 2024 | 14,544 | 13,068 | 1,476 | 13,037 | 2,036 |
| 2025 | 13,656 | 12,797 | 859 | 12,834 | 1,999 |
| 2026 | 4,222 | 4,086 | 136 | 4,137 | 742 |

- **2018 is partial.** About 21% fewer funds than 2019, probably because funds
  with year ends from January to May 2018 weren't yet required to file. The
  missing funds aren't random (fund families share year ends), so 2018 isn't
  comparable with later years.
- **2026 is incomplete.** Only year ends up to August 2026 have been filed.
- **2025 is missing some filings.** Fund companies that filed in 2023 and
  2024, never said "last filing", and have nothing for 2025: 61, against 14 to
  33 in 2020 to 2024. This fits the SEC's note that filings in N-CEN schema
  version 3.1 aren't included yet (still on the SEC page, reviewed
  30 Sept 2026). The missing companies held about $0.8tn in 2024 (over 2% of
  assets), led by four Capital Group American Funds (Growth Fund of America,
  New Perspective, Income Fund of America, SmallCap World: $577bn). These file
  every year in Q4 and are absent from 2025 Q4. By 2024 main custodian the
  gap is roughly State Street $424bn, JPMorgan $252bn, U.S. Bank $68bn, BNY
  $61bn, BBH $19bn, so it biases 2025 asset share against State Street and
  JPMorgan and fund-count share against U.S. Bank.
- **Distinct funds exceed originals in 2018 and 2025**, so some funds appear
  only in an amendment for those years. In other years some funds have two
  originals in one report year (a change of year end, see the cleaning rules).

## Quirks to handle

- **Missing values come in two forms:** empty fields, and placeholder text
  (`N/A` in LEI and name, `XX` in country). Load with
  `keep_default_na=False, na_values=[""]` so pandas only treats empty fields
  as missing, then decide per column what counts as missing. `NA` in COUNTRY
  is Namibia.
- **Amendments duplicate funds.** An N-CEN/A repeats the whole filing (in the
  example checked, identical fund and custodian data). An amendment can be
  filed in a later quarter than the original, so remove duplicates across all
  quarters, not one at a time.
- **Two asset columns.** Use monthly if positive, otherwise daily if positive,
  otherwise treat as no assets. `COALESCE(daily, monthly)` would go wrong,
  because zeros aren't NULL.
- **Net assets are averages over each fund's financial year**, not year-end
  values, so totals lag the market by about half a year (assets rose in
  report year 2022 even though markets fell). Funds with different year ends
  average over different months.
- **Fund type flags are 'Y' or empty**, while CUSTODIAN flags are Y/N.
- **"Not a sub-custodian" isn't "main custodian".** Futures brokers and
  depositories are also marked N.
- **Non-banks are typed as Bank**, e.g. Franklin Templeton Investor Services
  (a transfer agent), The Goldman Sachs Group, Charles Schwab, Empower Capital
  Management, Interactive Brokers, and two funds that list themselves
  (Fundrise, Daxor).
- **LEIs can be wrong, not just missing.** Checked on GLEIF in Phase 4:
  NatWest Markets' and the Deutsche Bundesbank's LEIs appear next to "The Bank
  of New York Mellon SA/NV"; BNY's LEI appears with O and 0 swapped
  (`HPFHU00Q28E4NONFVK49`, no GLEIF record); a fund family listing BNY and
  BBH has their LEIs swapped; State Street's name appears with U.S. Bank's
  LEI; JPMorgan Chase Bank's name appears with J.P. Morgan Securities' LEI.
- **Double counting:** funds of funds (about $1.1tn) and master-feeder funds
  (about $0.48tn), together roughly 9% of monthly assets.
- **Closed-end funds have no series ID.** Use the CIK instead.
- **Filings missing from the data:** schema 3.1 filings, about $0.8tn of 2025
  assets (see coverage above), plus a few hundred funds a year in filings
  with no fund rows.

## Cleaned tables (Phase 4)

### clean_filings

Built by `sql/01_clean_filings.sql`. Checks in `sql/00_dedupe_checks.sql`.

**One row is:** one fund in one report year. 103,742 rows (all report years
2018 to 2026). Unique index on `(fund_key, report_year)`, index on `FUND_ID`.

| Column | Meaning |
|---|---|
| fund_key | `COALESCE(SERIES_ID, CIK)`: the fund's ID across years |
| report_year | Year of REPORT_ENDING_PERIOD, as text (`'2024'`) |
| SERIES_ID, CIK, FUND_ID, ACCESSION_NUMBER | IDs of the filing that was kept. FUND_ID joins to CUSTODIAN |
| SUBMISSION_TYPE, FILING_DATE, REPORT_ENDING_PERIOD | Details of the filing that was kept |
| REGISTRANT_NAME, INVESTMENT_COMPANY_TYPE | From REGISTRANT |
| FUND_NAME | From FUND_REPORTED_INFO |
| net_assets | Monthly average if positive, else daily average if positive, else NULL |
| IS_ETF, IS_INDEX, IS_MONEY_MARKET, IS_FUND_OF_FUND, IS_MASTER_FEEDER, IS_INTERVAL, IS_TARGET_DATE, IS_MULTI_INVERSE_INDEX | Fund type flags, 'Y' or NULL |
| HAS_CUSTODIAN_HIRED_FIRED_MI | Custodian hired/fired flag, Y/N |

| Report year | Funds | No assets | Net assets ($tn) | Kept rows that are amendments |
|---|---|---|---|---|
| 2018 | 10,098 | 79 | 21.96 | 3,698 |
| 2019 | 12,794 | 51 | 26.49 | 2,073 |
| 2020 | 12,454 | 54 | 29.11 | 1,241 |
| 2021 | 12,604 | 51 | 34.64 | 1,039 |
| 2022 | 12,882 | 29 | 35.12 | 1,161 |
| 2023 | 12,902 | 35 | 34.04 | 1,409 |
| 2024 | 13,037 | 39 | 38.66 | 1,240 |
| 2025 | 12,834 | 34 | 42.12 | 803 |
| 2026 | 4,137 | 15 | 14.47 | 136 |

Funds per year match the Phase 3 distinct-fund counts exactly. The asset
totals include the double counting above.

### custodian_lei_rules, custodian_name_rules, custodian_map

Built by `sql/02_custodian_map.sql`. Checks in
`sql/00_custodian_map_checks.sql`.

- **custodian_lei_rules:** 14 LEIs, each verified on GLEIF (Dec 2026), with
  group, category and GLEIF legal name. The eight main banks (State Street,
  BNY, JPMorgan Chase Bank, U.S. Bank, BBH, Northern Trust, Citibank, UMB
  Bank), plus BNY SA/NV (`MMYX0N4ZEZ13Z4XCG897`), BNY Mellon Corporation,
  BNY Mellon N.A., U.S. Bancorp, UMB Financial Corporation and J.P. Morgan
  Securities (non-bank).
- **custodian_name_rules:** `LIKE` patterns on `UPPER(TRIM(name))` with a
  priority. Non-banks and exceptions (priority 10 and 15) are checked before
  the bank groups (priority 20). Patterns are kept specific: `'%JPMORGAN%'`,
  not `'%MORGAN%'` (Morgan Stanley); `'%CITIBANK%'`, not `'%CITI%'`.
- **custodian_map:** one row per distinct raw (CUSTODIAN_NAME, CUSTODIAN_LEI)
  pair that can be a main custodian (545 pairs). Columns: `raw_name`,
  `raw_lei`, `name_clean`, `lei_group`, `lei_category`, `name_group`,
  `name_category`, `custodian_group`, `category` (`bank` or `non-bank`),
  `match_method` (`name`, `lei` or `unmapped`), `lei_conflict` (1 if LEI and
  name point to different groups or categories). Unique index on
  `(raw_name, raw_lei)`.

Groups: BNY, State Street, JPMorgan, Citi, BBH, Northern Trust, U.S. Bank,
UMB, Other.

**The name decides, the LEI is the fallback.** Where both matched a rule but
disagreed (8 pairs), the name was right every time, and the wrong LEIs above
show why. Pairs: 398 by name, 12 by LEI only, 135 unmapped. Unmapped pairs
go to Other / bank: small banks (Huntington, MUFG Union Bank, Fifth Third,
Wells Fargo, Boston Trust) and a couple of brokers (Wedbush, Weeden) that
stay labelled bank. Unmapped is about $1.7tn of $240tn (0.7%) for 2019 to
2025.

### custodian_overrides, primary_custodians

Built by `sql/03_primary_custodians.sql`. Checks in
`sql/00_primary_custodian_checks.sql`.

**primary_custodians, one row is:** one custodian group assigned to one fund
in one report year, with a weight. Weights for a fund-year add up to 1.
Unique index on `(fund_key, report_year, custodian_group)`. Covers all
103,742 fund-years.

| Column | Meaning |
|---|---|
| fund_key, report_year | Join to clean_filings |
| custodian_group | Assigned group, or `None identified` |
| weight | Share of the fund given to this group (1, 0.5, 0.33...) |
| assign_rule | Which rule assigned it (see below) |
| custodian_set | All groups assigned to the fund-year, alphabetical, e.g. `JPMorgan + State Street`. For detecting switches |

Market share:
- by fund count: `SUM(weight)`
- by assets: `SUM(weight * net_assets)`, joining clean_filings on
  `fund_key` and `report_year`

**Rules**, from main custodian candidates (`IS_SUB_CUSTODIAN = 'N'` and
custody type Bank or Self), mapped to groups, counted once per group:

| assign_rule | When | Fund-years 2019-2025 | Assets ($tn) |
|---|---|---|---|
| single | Exactly one group, a bank | 84,857 | 229.04 |
| equal_split | Two or more bank groups: each gets 1/n | 1,939 | 5.44 |
| override | The family's own documents name a primary custodian | 59 | 2.62 |
| bank_preferred | One bank group plus non-banks: the bank gets it all | 1,129 | 1.98 |
| none | No candidate at all: `None identified` | 1,329 | 0.87 |
| non_bank_only | Only non-banks listed: split equally | 194 | 0.23 |
| **Total** | | **89,507** | **240.18** |

- **Why an equal split:** N-CEN lists a fund's custodians but not how its
  assets are divided between them. The two big pairs are BNY + JPMorgan
  ($3.6tn of fund-years, mostly money market funds) and JPMorgan + State
  Street ($2.5tn, mostly T. Rowe Price).
- **custodian_overrides** has one row: BlackRock Liquidity Funds (CIK
  0000097098) goes to JPMorgan. Its June 2017 SAI supplement says JPMorgan
  holds and settles all fund assets and BNY holds certain cash assets only
  (https://www.sec.gov/Archives/edgar/data/0000097098/000119312517201572/d409584d497.htm).
  Assumed unchanged for 2019 to 2025; a later SAI wasn't checked. A 2013
  filing called BNY "the Custodian", so these funds probably moved from BNY
  to JPMorgan before our data starts.
- **Checked and not overridden:** Vanguard CMT Funds (its SAI names BNY and
  JPMorgan as joint custodians and possible repo custodians, no primary) and
  Fidelity Hereford Street Trust (custody agreements with both banks,
  differing by fund). They keep the equal split.

## Cleaning rules (Phase 4, final)

- **Fund ID:** `COALESCE(SERIES_ID, CIK)`.
- **Report year:** year of REPORT_ENDING_PERIOD. Analysis years 2019 to 2025;
  2018 shown at most with a caveat, 2026 left out. 2025 is provisional
  because of the missing schema 3.1 filings.
- **One filing per fund per report year**, chosen in this order: latest
  REPORT_ENDING_PERIOD in the year, then latest FILING_DATE, then N-CEN/A
  before N-CEN, then highest ACCESSION_NUMBER. Measured first: 87.6% of
  fund-years had one row, 12.1% had amendments only, 0.3% (311) had two
  period ends (mostly year-end changes, e.g. whole closed-end families moving
  together). Known side effect: S000000378 keeps a mistyped 30 Apr 2020 row
  (its real year end is 31 Mar); same fund, no effect on shares.
- **Net assets:** monthly if positive, else daily if positive, else NULL.
- **Main custodian candidates:** `IS_SUB_CUSTODIAN = 'N'` and custody type
  Bank or Self.
- **Custodian groups:** name rules first, verified LEIs as fallback, then
  Other / bank. Every LEI relied on was checked on GLEIF.
- **Several candidates:** reduce to distinct groups, prefer banks over
  non-banks, apply sourced overrides, otherwise split equally between banks.

## Still open

- **2025 gap:** show 2025 as provisional, end the trend at 2024, or carry
  forward each missing fund's 2024 custodian and assets (flagged as estimated)
  and show results with and without them. To decide in Phase 5.
- **Double counting:** keep funds of funds and feeders in the fund-count
  share; decide in Phase 5 whether to exclude them from the asset share.
- **Switching cross-check:** use HAS_CUSTODIAN_HIRED_FIRED_MI only. It is a
  weak check, since it probably includes sub-custodian changes.
- **Readme checks:** what MI and CE mean in the hired/fired columns, and what
  CUSTODIAN.SOURCE `Part D` covers.
