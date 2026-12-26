-- 01_clean_filings.sql
--
-- Builds clean_filings: one row per fund per report year.
--
-- Fund:        series ID, or the registrant's CIK for funds with no series ID
--              (standalone closed-end funds).
-- Report year: year of REPORT_ENDING_PERIOD (the fund's financial year end).
--
-- Rule for choosing one filing per fund-year, in this order:
--   1. latest REPORT_ENDING_PERIOD in the year (handles year-end changes)
--   2. latest FILING_DATE (handles amendments)
--   3. N-CEN/A before N-CEN (handles same-day amendments)
--   4. highest ACCESSION_NUMBER (last resort, makes the result deterministic)
-- Evidence for the rule: sql/00_dedupe_checks.sql
--
-- Known side effect: S000000378 2020 keeps a 30 Apr 2020 row that was a typo
-- (its real year end is 31 Mar). Same fund, almost certainly the same
-- custodian and assets, so no effect on market share.
--
-- All report years (2018 to 2026) are kept. Filtering to the analysis
-- years happens later.
--
-- Expected result: 103,742 rows.

DROP TABLE IF EXISTS clean_filings;

CREATE TABLE clean_filings AS
WITH fund_rows AS (
    SELECT
        -- keys
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        f.SERIES_ID,
        s.CIK,
        f.FUND_ID,
        f.ACCESSION_NUMBER,

        -- filing details
        s.SUBMISSION_TYPE,
        s.FILING_DATE,
        s.REPORT_ENDING_PERIOD,

        -- who
        r.REGISTRANT_NAME,
        r.INVESTMENT_COMPANY_TYPE,
        f.FUND_NAME,

        -- size: monthly average if positive, else daily average if positive,
        -- else NULL (zeros are not treated as real values)
        CASE
            WHEN f.MONTHLY_AVG_NET_ASSETS > 0 THEN f.MONTHLY_AVG_NET_ASSETS
            WHEN f.DAILY_AVG_NET_ASSETS   > 0 THEN f.DAILY_AVG_NET_ASSETS
        END                                       AS net_assets,

        -- fund type flags ('Y' or NULL, never 'N')
        f.IS_ETF,
        f.IS_INDEX,
        f.IS_MONEY_MARKET,
        f.IS_FUND_OF_FUND,
        f.IS_MASTER_FEEDER,
        f.IS_INTERVAL,
        f.IS_TARGET_DATE,
        f.IS_MULTI_INVERSE_INDEX,

        -- custodian hired/fired flag (the _CE column is always empty)
        f.HAS_CUSTODIAN_HIRED_FIRED_MI
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
    JOIN REGISTRANT r ON r.ACCESSION_NUMBER = f.ACCESSION_NUMBER
),
ranked AS (
    SELECT
        fund_rows.*,
        ROW_NUMBER() OVER (
            PARTITION BY fund_key, report_year
            ORDER BY
                REPORT_ENDING_PERIOD DESC,
                FILING_DATE DESC,
                CASE WHEN SUBMISSION_TYPE = 'N-CEN/A' THEN 0 ELSE 1 END ASC,
                ACCESSION_NUMBER DESC
        ) AS rn
    FROM fund_rows
)
SELECT
    fund_key,
    report_year,
    SERIES_ID,
    CIK,
    FUND_ID,
    ACCESSION_NUMBER,
    SUBMISSION_TYPE,
    FILING_DATE,
    REPORT_ENDING_PERIOD,
    REGISTRANT_NAME,
    INVESTMENT_COMPANY_TYPE,
    FUND_NAME,
    net_assets,
    IS_ETF,
    IS_INDEX,
    IS_MONEY_MARKET,
    IS_FUND_OF_FUND,
    IS_MASTER_FEEDER,
    IS_INTERVAL,
    IS_TARGET_DATE,
    IS_MULTI_INVERSE_INDEX,
    HAS_CUSTODIAN_HIRED_FIRED_MI
FROM ranked
WHERE rn = 1;

-- Fails if any fund-year appears twice, so it doubles as a check.
CREATE UNIQUE INDEX idx_clean_filings_fund_year
    ON clean_filings (fund_key, report_year);

-- FUND_ID is used to join CUSTODIAN in 03_primary_custodians.sql.
CREATE INDEX idx_clean_filings_fund_id
    ON clean_filings (FUND_ID);
