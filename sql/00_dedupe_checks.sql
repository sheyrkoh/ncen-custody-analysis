WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
),
per_fund_year AS (
SELECT fund_key, report_year, COUNT(*) AS n_rows, COUNT(DISTINCT REPORT_ENDING_PERIOD) AS n_periods FROM fund_rows
GROUP BY fund_key, report_year
)
SELECT n_rows, n_periods, COUNT(*) AS fund_years
FROM per_fund_year
GROUP BY n_rows, n_periods
ORDER BY n_rows, n_periods;


WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
),
per_fund_year AS (
SELECT fund_key, report_year, COUNT(*) AS n_rows, COUNT(DISTINCT REPORT_ENDING_PERIOD) AS n_periods FROM fund_rows
GROUP BY fund_key, report_year
)
SELECT fr.fund_key, fr.report_year, fr.REPORT_ENDING_PERIOD, fr.FILING_DATE, fr.SUBMISSION_TYPE
FROM fund_rows fr
JOIN per_fund_year pfy
  ON fr.fund_key = pfy.fund_key
 AND fr.report_year = pfy.report_year
WHERE pfy.n_periods = 2
ORDER BY fr.fund_key, fr.report_year, fr.FILING_DATE
LIMIT 40;


WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
),
maxes AS (
    SELECT
        fund_key,
        report_year,
        MAX(REPORT_ENDING_PERIOD)            AS max_period,
        MAX(FILING_DATE)                     AS max_filed,
        COUNT(DISTINCT REPORT_ENDING_PERIOD) AS n_periods
    FROM fund_rows
    GROUP BY fund_key, report_year
)
SELECT
    COUNT(*)                                          AS latest_filed_rows,
    COUNT(DISTINCT fr.fund_key || fr.report_year)     AS fund_years,
    SUM(fr.REPORT_ENDING_PERIOD <> m.max_period)      AS disagreements
FROM fund_rows fr
JOIN maxes m
  ON fr.fund_key = m.fund_key
 AND fr.report_year = m.report_year
WHERE m.n_periods = 2
  AND fr.FILING_DATE = m.max_filed;
  
  
WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
),
maxes AS (
    SELECT
        fund_key,
        report_year,
        MAX(REPORT_ENDING_PERIOD)            AS max_period,
        MAX(FILING_DATE)                     AS max_filed,
        COUNT(DISTINCT REPORT_ENDING_PERIOD) AS n_periods
    FROM fund_rows
    GROUP BY fund_key, report_year
),
flagged AS (
    SELECT DISTINCT fr.fund_key, fr.report_year
    FROM fund_rows fr
    JOIN maxes m
      ON fr.fund_key = m.fund_key
     AND fr.report_year = m.report_year
    WHERE m.n_periods = 2
      AND fr.FILING_DATE = m.max_filed
      AND fr.REPORT_ENDING_PERIOD <> m.max_period
)
SELECT fr.fund_key, fr.report_year, fr.REPORT_ENDING_PERIOD,
       fr.FILING_DATE, fr.SUBMISSION_TYPE, fr.FUND_ID
FROM fund_rows fr
JOIN flagged g
  ON fr.fund_key = g.fund_key
 AND fr.report_year = g.report_year
ORDER BY fr.fund_key, fr.report_year, fr.FILING_DATE, fr.REPORT_ENDING_PERIOD;


WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
)
SELECT fund_key, report_year, REPORT_ENDING_PERIOD, FILING_DATE, SUBMISSION_TYPE
FROM fund_rows
WHERE fund_key IN ('S000000378', 'S000085549', 'S000088743')
ORDER BY fund_key, FILING_DATE;


WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
),
same_day AS (
    SELECT
        fund_key,
        report_year,
        REPORT_ENDING_PERIOD,
        FILING_DATE,
        COUNT(*)                            AS n_rows,
        GROUP_CONCAT(SUBMISSION_TYPE, ' + ') AS types
    FROM fund_rows
    GROUP BY fund_key, report_year, REPORT_ENDING_PERIOD, FILING_DATE
    HAVING COUNT(*) > 1
)
SELECT types, n_rows, COUNT(*) AS n_groups
FROM same_day
GROUP BY types, n_rows
ORDER BY n_groups DESC;

WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.ACCESSION_NUMBER,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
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
SELECT COUNT(*) AS kept_rows
FROM ranked
WHERE rn = 1;

WITH fund_rows AS (
    SELECT
        COALESCE(f.SERIES_ID, s.CIK)              AS fund_key,
        strftime('%Y', s.REPORT_ENDING_PERIOD)    AS report_year,
        s.REPORT_ENDING_PERIOD,
        s.FILING_DATE,
        s.SUBMISSION_TYPE,
        f.ACCESSION_NUMBER,
        f.FUND_ID
    FROM FUND_REPORTED_INFO f
    JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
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
SELECT fund_key, report_year, REPORT_ENDING_PERIOD, FILING_DATE,
       SUBMISSION_TYPE, ACCESSION_NUMBER, rn
FROM ranked
WHERE fund_key IN ('S000081510', 'S000000378')
ORDER BY fund_key, report_year, rn;

-- 1. Total: should be 103,742
SELECT COUNT(*) FROM clean_filings;

-- 2. Funds per year: should match the "distinct funds" column from Phase 3
--    (2019 12,794 / 2020 12,454 / ... / 2025 12,834)
SELECT report_year,
       COUNT(*)                                          AS funds,
       SUM(net_assets IS NULL)                           AS no_assets,
       ROUND(SUM(net_assets) / 1e12, 2)                  AS assets_tn,
       SUM(SUBMISSION_TYPE = 'N-CEN/A')                  AS kept_amendments
FROM clean_filings
GROUP BY report_year
ORDER BY report_year;