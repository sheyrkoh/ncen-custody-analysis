# Data dictionary

Source: SEC Form N-CEN data sets, one zip per quarter, published at
https://www.sec.gov/data-research/sec-markets-data/form-n-cen-data-sets.
Full column definitions are in the SEC readme (`ncen_readme.htm` in each zip).

Everything below was checked on the 2025 Q1 file (filings submitted
January to March 2025). Numbers in brackets are from that quarter.

## How the tables link

A filing (SUBMISSION) is made by one fund company (REGISTRANT) and covers one
or more funds (FUND_REPORTED_INFO). Each fund lists its custodians (CUSTODIAN).

```
SUBMISSION  --ACCESSION_NUMBER--  REGISTRANT        (one to one)
SUBMISSION  --ACCESSION_NUMBER--  FUND_REPORTED_INFO (one to many)
FUND_REPORTED_INFO  --FUND_ID--   CUSTODIAN          (one to many)
```

In 2025 Q1 every fund links to a filing and every custodian row links to a
fund, with no orphans either way.

## SUBMISSION

**One row is:** one filing.
**Key:** ACCESSION_NUMBER (unique, 1,956 rows).

| Column | Meaning | Notes |
|---|---|---|
| ACCESSION_NUMBER | EDGAR's ID for the filing, e.g. `0001752724-25-022790` | The first part identifies who submitted it (often a filing agent), not the fund |
| SUBMISSION_TYPE | N-CEN (original) or N-CEN/A (amendment) | 1,876 N-CEN, 80 N-CEN/A |
| CIK | The fund company's SEC ID | Text with leading zeros, keep as text |
| FILING_DATE | Date the filing was submitted | Text like `14-FEB-2025`, sorts wrongly until converted to `YYYY-MM-DD` |
| REPORT_ENDING_PERIOD | End of the fund company's financial year that the filing covers | Same text format. Defines the "report year" |

## REGISTRANT

**One row is:** the fund company behind one filing (a trust or corporation
that can hold many funds).
**Key:** ACCESSION_NUMBER (one to one with SUBMISSION, same 1,956 values).

| Column | Meaning | Notes |
|---|---|---|
| REGISTRANT_NAME | Name of the fund company | e.g. BNY Mellon Strategic Funds, Inc. |
| CIK | Fund company's SEC ID | Same as in SUBMISSION |
| INVESTMENT_COMPANY_TYPE | The SEC form the company registers on | See below |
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

Our market is N-1A, N-2 and N-3. N-4, N-6 and S-6 filings have no fund rows,
and the insurance accounts mostly invest in funds that file their own N-CEN.

Of the 23 N-1A filings with no funds, 15 are wind-downs or empty shells
(0 series). 8 report series but have no fund rows (e.g. ETF Series Solutions,
53 series). Still unexplained: recheck across quarters.

## FUND_REPORTED_INFO

**One row is:** one fund (series) in one filing.
**Key:** FUND_ID (unique, 6,881 rows from 1,237 filings).

The same fund appears more than once if its filing was amended. Example:
BNY Mellon Global Stock Fund (series S000015656) appears in an N-CEN filed
13 Feb 2025 and an N-CEN/A filed 14 Feb 2025 for the same year end.

| Column | Meaning | Notes |
|---|---|---|
| FUND_ID | ID for a fund within a filing | Made of accession number, CIK and series ID, joined with `_` |
| ACCESSION_NUMBER | The filing the row came from | Joins to SUBMISSION and REGISTRANT |
| SERIES_ID | The fund's permanent SEC ID, e.g. `S000015656` | Stays the same across years and filings, so it's the ID for tracking a fund over time |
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
| HAS_CUSTODIAN_HIRED_FIRED_MI | Whether the fund hired or fired a custodian during the year | **To check in the readme:** what MI and CE mean. Probably the management company section and the closed-end fund section of the form |
| HAS_CUSTODIAN_HIRED_FIRED_CE | As above | As above |

**The fund type flags are 'Y' or empty, never 'N'.** `= 'N'` and `<> 'Y'` both
return nothing. Use `IS NULL` or `COALESCE(flag, 'N')`.

Net assets in 2025 Q1 by form: N-1A $17.6tn monthly plus $3.0tn daily,
N-2 $0.20tn, N-3 $0.26tn monthly plus $0.01tn daily. No fund has a positive
value in both asset columns.

## CUSTODIAN

**One row is:** one custodian listed by one fund in one filing. Most rows are
foreign sub-custodians, one per country the fund invests in.
**Key:** none. Joins to FUND_REPORTED_INFO on FUND_ID. 86,839 rows, about
12.6 per fund.

| Column | Meaning | Notes |
|---|---|---|
| FUND_ID | The fund this custodian belongs to | |
| SOURCE | Which part of the form the row came from (`Part C` or `Part D`) | **To check in the readme** what Part D covers |
| CUSTODIAN_NAME | Custodian's name as typed by the filer | Many spellings per bank (U.S. Bank has at least 5). One row is `N/A` |
| CUSTODIAN_LEI | Legal Entity Identifier, 20 characters | `N/A` in 8,645 rows. Same LEI across a bank's spellings. Branches share the parent's LEI, subsidiaries have their own, so a bank group can have several |
| STATE | US state | Empty in 77,894 rows, because most custodians are foreign |
| COUNTRY | Two-letter country code | `NA` is Namibia (225 rows), not missing. `XX` means unknown |
| IS_AFFILIATED | Y if the custodian belongs to the same group as the fund or its manager | Y/N. e.g. BNY for BNY's own funds |
| IS_SUB_CUSTODIAN | Y if it holds assets on behalf of the main custodian | Y/N. 'N' does not mean main custodian (see custody types) |
| CUSTODY_TYPE | The legal basis for the custody arrangement | Stored as text, e.g. `Bank - section 17(f)(1) (15 U.S.C. 80a-17(f)(1))`, not as a number |
| OTHER_CUSTODIAN_DESC | Description when the custody type is Other | Filled in only 82 rows |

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

## Quirks to handle in cleaning

- **Missing values come in two forms:** empty fields, and placeholder text
  (`N/A` in LEI and name, `XX` in country). Load with
  `keep_default_na=False, na_values=[""]` so pandas only treats empty fields
  as missing, then decide per column what counts as missing. `NA` in COUNTRY
  is Namibia.
- **Amendments duplicate funds.** An N-CEN/A repeats the whole filing (in the
  example checked, identical fund and custodian data). An amendment can be
  filed in a later quarter than the original, so remove duplicates across all
  quarters, not one at a time.
- **Dates are text** like `14-FEB-2025`. Convert before sorting or comparing.
- **Two asset columns.** Use monthly if positive, otherwise daily if positive,
  otherwise treat as no assets. `COALESCE(daily, monthly)` would go wrong,
  because zeros aren't NULL.
- **Fund type flags are 'Y' or empty**, while CUSTODIAN flags are Y/N.
- **"Not a sub-custodian" isn't "main custodian".** Futures brokers and
  depositories are also marked N.
- **Non-banks are typed as Bank**, e.g. Franklin Templeton Investor Services
  (a transfer agent), The Goldman Sachs Group, Charles Schwab, Empower Capital
  Management.
- **Funds with no or several main custodians.** Under the candidate rule
  below: 96 funds have none (about $11bn, around 0.05% of assets), 6,499 have
  one, 265 have two, 21 have three or more.
- **Some fund families split custody between two banks**, e.g. T. Rowe Price
  funds list JPMorgan and State Street (85 funds with that pair).
- **LEIs can be wrong.** "US Bank" appears with LEI N1GZ7BBF3NP8GI976H15 as
  well as U.S. Bank's usual 6BYL5QZYBDK8S7L73M02. Check on GLEIF.
- **Double counting:** funds of funds (about $1.1tn) and master-feeder funds
  (about $0.48tn), together roughly 9% of monthly assets.
- **Filings missing from the data:** the SEC says filings made in N-CEN schema
  3.1 (EDGAR 25.2) aren't included yet (still true on 2026-11-10). Recent
  quarters may be incomplete.
- **15 closed-end funds** have no custodians and no net assets.

## Candidate rules for Phase 4 (not final)

- **Main custodian:** `IS_SUB_CUSTODIAN = 'N'` and custody type Bank or Self.
  Still needed: a rule for funds with none (group as "no main custodian
  identified") and for funds with two or more (prefer real banks over
  non-banks, then decide how to split two-bank funds).
- **Net assets:** monthly if positive, else daily if positive.
- **Custodian groups:** map by LEI first (a list of LEIs per bank group), then
  by cleaned-up name where the LEI is `N/A`, then review what's left.
- **Double counting:** keep funds of funds and feeders in the fund-count
  share, consider excluding them from the asset share.
