-- 5a.
-- 1.  Check duplicate keys across quarters
SELECT COUNT(DISTINCT s.ACCESSION_NUMBER), COUNT(*) FROM SUBMISSION s 
LEFT JOIN REGISTRANT r on s.ACCESSION_NUMBER = r.ACCESSION_NUMBER;

SELECT COUNT(*) FROM SUBMISSION s 
INNER JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER;

SELECT COUNT(*), COUNT(DISTINCT FUND_ID) FROM FUND_REPORTED_INFO;

-- 2. Nulls in key columns
SELECT SUM(ACCESSION_NUMBER IS NULL) AS acc_null, SUM(CIK IS NULL) AS CIK_null, SUM(SUBMISSION_TYPE IS NULL) AS sub_type_null, SUM(FILING_DATE IS NULL) AS file_date_null, SUM(REPORT_ENDING_PERIOD IS NULL) AS end_period_null
FROM SUBMISSION;

SELECT
    COUNT(*)                        AS n_rows,
    SUM(FUND_ID IS NULL)            AS null_fund_id,
    SUM(ACCESSION_NUMBER IS NULL)   AS null_accession,
    SUM(SERIES_ID IS NULL)          AS null_series_id
FROM FUND_REPORTED_INFO;

SELECT
    COUNT(*)              AS n_rows,
    SUM(FUND_ID IS NULL)  AS null_fund_id
FROM CUSTODIAN;

-- 2b. If SERIES_ID has nulls: which kind of fund company are they from?
SELECT
    r.INVESTMENT_COMPANY_TYPE,
    COUNT(*)                  AS funds,
    SUM(f.SERIES_ID IS NULL)  AS null_series_id
FROM FUND_REPORTED_INFO f
JOIN REGISTRANT r ON r.ACCESSION_NUMBER = f.ACCESSION_NUMBER
GROUP BY r.INVESTMENT_COMPANY_TYPE
ORDER BY funds DESC;

-- 2c. Filings with more than one fund row lacking a series ID (want 0)
SELECT COUNT(*) AS filings_with_several
FROM (
    SELECT ACCESSION_NUMBER
    FROM FUND_REPORTED_INFO
    WHERE SERIES_ID IS NULL
    GROUP BY ACCESSION_NUMBER
    HAVING COUNT(*) > 1
);

-- 2d. The five N-1A rows with no series ID
SELECT f.QUARTER, r.REGISTRANT_NAME, f.FUND_NAME, f.FUND_ID, s.SUBMISSION_TYPE
FROM FUND_REPORTED_INFO f
JOIN REGISTRANT r ON r.ACCESSION_NUMBER = f.ACCESSION_NUMBER
JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
WHERE f.SERIES_ID IS NULL AND r.INVESTMENT_COMPANY_TYPE = 'N-1A';

-- 3. Date ranges
SELECT
    MIN(FILING_DATE), MAX(FILING_DATE),
    MIN(REPORT_ENDING_PERIOD), MAX(REPORT_ENDING_PERIOD)
FROM SUBMISSION;

-- 3b. Filings by year of report period end
SELECT
    SUBSTR(REPORT_ENDING_PERIOD, 1, 4)  AS report_year,
    COUNT(*)                            AS filings
FROM SUBMISSION
GROUP BY report_year
ORDER BY report_year;

-- 4. Orphans
-- Fund rows with no matching filing
SELECT COUNT(*) AS orphan_funds
FROM FUND_REPORTED_INFO f
LEFT JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
WHERE s.ACCESSION_NUMBER IS NULL;

-- Custodian rows with no matching fund
SELECT COUNT(*) AS orphan_custodians
FROM CUSTODIAN c
LEFT JOIN FUND_REPORTED_INFO f ON f.FUND_ID = c.FUND_ID
WHERE f.FUND_ID IS NULL;

-- 5b. Fund rows and distinct funds by report year
SELECT
    SUBSTR(s.REPORT_ENDING_PERIOD, 1, 4)              AS report_year,
    COUNT(*)                                          AS fund_rows,
    SUM(s.SUBMISSION_TYPE = 'N-CEN')                  AS original_rows,
    SUM(s.SUBMISSION_TYPE = 'N-CEN/A')                AS amendment_rows,
    COUNT(DISTINCT COALESCE(f.SERIES_ID, s.CIK))      AS distinct_funds,
    COUNT(DISTINCT s.CIK)                             AS distinct_registrants
FROM FUND_REPORTED_INFO f
JOIN SUBMISSION s ON s.ACCESSION_NUMBER = f.ACCESSION_NUMBER
GROUP BY report_year
ORDER BY report_year;

-- 5c.
-- 5c. Registrants that reported funds two years running, then nothing the next year
WITH reg_years AS (
    -- one row per registrant per report year, with its number of funds
    SELECT
        s.CIK,
        CAST(SUBSTR(s.REPORT_ENDING_PERIOD, 1, 4) AS INTEGER)  AS yr,
        COUNT(DISTINCT COALESCE(f.SERIES_ID, s.CIK))           AS funds
    FROM SUBMISSION s
    JOIN FUND_REPORTED_INFO f ON f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    GROUP BY s.CIK, yr
),
ever_last AS (
    -- 1 if the registrant ever ticked "this is my last filing"
    SELECT s.CIK, MAX(r.IS_LAST_FILING = 'Y') AS said_last
    FROM SUBMISSION s
    JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    GROUP BY s.CIK
),
gaps AS (
    -- reported in year a and a+1, but not a+2
    SELECT b.CIK, b.yr + 1 AS missing_year, b.funds AS funds_year_before
    FROM reg_years a
    JOIN reg_years b ON b.CIK = a.CIK AND b.yr = a.yr + 1
    WHERE NOT EXISTS (
        SELECT 1 FROM reg_years c WHERE c.CIK = b.CIK AND c.yr = b.yr + 1
    )
)
SELECT
    g.missing_year,
    COUNT(*)                     AS registrants_gone,
    SUM(g.funds_year_before)     AS funds_year_before,
    SUM(l.said_last)             AS said_last_filing,
    SUM(EXISTS (
        SELECT 1 FROM reg_years d WHERE d.CIK = g.CIK AND d.yr > g.missing_year
    ))                           AS came_back_later
FROM gaps g
LEFT JOIN ever_last l ON l.CIK = g.CIK
WHERE g.missing_year BETWEEN 2020 AND 2025
GROUP BY g.missing_year
ORDER BY g.missing_year;

-- 5c follow-up. Unexplained 2025 disappearances, sized by 2024 net assets
WITH reg_years AS (
    SELECT s.CIK, CAST(SUBSTR(s.REPORT_ENDING_PERIOD, 1, 4) AS INTEGER) AS yr,
           COUNT(DISTINCT COALESCE(f.SERIES_ID, s.CIK)) AS funds
    FROM SUBMISSION s
    JOIN FUND_REPORTED_INFO f ON f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    GROUP BY s.CIK, yr
),
ever_last AS (
    SELECT s.CIK, MAX(r.IS_LAST_FILING = 'Y') AS said_last
    FROM SUBMISSION s
    JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    GROUP BY s.CIK
),
gone_2025 AS (
    -- reported in 2023 and 2024, nothing in 2025, never said "last filing"
    SELECT b.CIK, b.funds
    FROM reg_years a
    JOIN reg_years b ON b.CIK = a.CIK AND b.yr = a.yr + 1
    LEFT JOIN ever_last l ON l.CIK = b.CIK
    WHERE b.yr = 2024
      AND NOT EXISTS (SELECT 1 FROM reg_years c WHERE c.CIK = b.CIK AND c.yr = 2025)
      AND COALESCE(l.said_last, 0) = 0
),
assets_2024 AS (
    -- 2024 net assets per registrant, originals only, using our asset rule
    SELECT s.CIK, MAX(r.REGISTRANT_NAME) AS registrant_name,
        SUM(CASE WHEN f.MONTHLY_AVG_NET_ASSETS > 0 THEN f.MONTHLY_AVG_NET_ASSETS
                 WHEN f.DAILY_AVG_NET_ASSETS > 0 THEN f.DAILY_AVG_NET_ASSETS
                 ELSE 0 END) AS net_assets
    FROM SUBMISSION s
    JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    JOIN FUND_REPORTED_INFO f ON f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    WHERE s.SUBMISSION_TYPE = 'N-CEN' AND s.REPORT_ENDING_PERIOD LIKE '2024%'
    GROUP BY s.CIK
)
SELECT g.CIK, a.registrant_name, g.funds, ROUND(a.net_assets / 1e9, 2) AS net_assets_bn
FROM gone_2025 g
LEFT JOIN assets_2024 a ON a.CIK = g.CIK
ORDER BY a.net_assets DESC;

SELECT ROUND(SUM(CASE WHEN f.MONTHLY_AVG_NET_ASSETS > 0 THEN f.MONTHLY_AVG_NET_ASSETS
                      WHEN f.DAILY_AVG_NET_ASSETS > 0 THEN f.DAILY_AVG_NET_ASSETS
                      ELSE 0 END) / 1e12, 2) AS total_2024_tn
FROM SUBMISSION s
JOIN FUND_REPORTED_INFO f ON f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
WHERE s.SUBMISSION_TYPE = 'N-CEN' AND s.REPORT_ENDING_PERIOD LIKE '2024%';


WITH reg_years AS (
    SELECT s.CIK, CAST(SUBSTR(s.REPORT_ENDING_PERIOD, 1, 4) AS INTEGER) AS yr
    FROM SUBMISSION s
    JOIN FUND_REPORTED_INFO f ON f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    GROUP BY s.CIK, yr
),
ever_last AS (
    SELECT s.CIK, MAX(r.IS_LAST_FILING = 'Y') AS said_last
    FROM SUBMISSION s
    JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    GROUP BY s.CIK
),
gone_2025 AS (
    SELECT b.CIK
    FROM reg_years a
    JOIN reg_years b ON b.CIK = a.CIK AND b.yr = a.yr + 1
    LEFT JOIN ever_last l ON l.CIK = b.CIK
    WHERE b.yr = 2024
      AND NOT EXISTS (SELECT 1 FROM reg_years c WHERE c.CIK = b.CIK AND c.yr = 2025)
      AND COALESCE(l.said_last, 0) = 0
),
funds_2024 AS (
    SELECT f.FUND_ID,
        CASE WHEN f.MONTHLY_AVG_NET_ASSETS > 0 THEN f.MONTHLY_AVG_NET_ASSETS
             WHEN f.DAILY_AVG_NET_ASSETS > 0 THEN f.DAILY_AVG_NET_ASSETS
             ELSE 0 END AS net_assets
    FROM SUBMISSION s
    JOIN FUND_REPORTED_INFO f ON f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    WHERE s.SUBMISSION_TYPE = 'N-CEN'
      AND s.REPORT_ENDING_PERIOD LIKE '2024%'
      AND s.CIK IN (SELECT CIK FROM gone_2025)
)
SELECT c.CUSTODIAN_NAME,
       COUNT(DISTINCT fu.FUND_ID)          AS funds,
       ROUND(SUM(fu.net_assets) / 1e9, 1)  AS net_assets_bn
FROM funds_2024 fu
JOIN CUSTODIAN c ON c.FUND_ID = fu.FUND_ID
WHERE c.IS_SUB_CUSTODIAN = 'N'
  AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
GROUP BY c.CUSTODIAN_NAME
ORDER BY net_assets_bn DESC;

SELECT r.REGISTRANT_NAME, s.SUBMISSION_TYPE, s.REPORT_ENDING_PERIOD, s.FILING_DATE, s.QUARTER
FROM SUBMISSION s
JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
WHERE s.CIK IN ('0000044201', '0000071516', '0000050013', '0000858744')
ORDER BY r.REGISTRANT_NAME, s.REPORT_ENDING_PERIOD;

-- 5d.
-- The hired/fired columns
SELECT
    r.INVESTMENT_COMPANY_TYPE,
    f.HAS_CUSTODIAN_HIRED_FIRED_MI  AS mi,
    f.HAS_CUSTODIAN_HIRED_FIRED_CE  AS ce,
    COUNT(*)                        AS fund_rows
FROM FUND_REPORTED_INFO f
JOIN REGISTRANT r ON r.ACCESSION_NUMBER = f.ACCESSION_NUMBER
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- Filings that list series but have no fund rows
SELECT
    SUBSTR(s.REPORT_ENDING_PERIOD, 1, 4)  AS report_year,
    COUNT(*)                              AS filings,
    SUM(r.TOTAL_SERIES)                   AS series_reported
FROM SUBMISSION s
JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
WHERE r.INVESTMENT_COMPANY_TYPE IN ('N-1A', 'N-2', 'N-3')
  AND r.TOTAL_SERIES > 0
  AND NOT EXISTS (
      SELECT 1 FROM FUND_REPORTED_INFO f WHERE f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
  )
GROUP BY report_year
ORDER BY report_year;

-- Filings that list series but have no funds
WITH empty AS (
    SELECT s.ACCESSION_NUMBER, s.CIK, s.REPORT_ENDING_PERIOD, r.REGISTRANT_NAME, r.TOTAL_SERIES
    FROM SUBMISSION s
    JOIN REGISTRANT r ON r.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    WHERE r.INVESTMENT_COMPANY_TYPE IN ('N-1A', 'N-2', 'N-3')
      AND r.TOTAL_SERIES > 0
      AND NOT EXISTS (
          SELECT 1 FROM FUND_REPORTED_INFO f WHERE f.ACCESSION_NUMBER = s.ACCESSION_NUMBER
      )
)
SELECT
    SUBSTR(e.REPORT_ENDING_PERIOD, 1, 4)  AS report_year,
    COUNT(*)                              AS filings,
    SUM(e.TOTAL_SERIES)                   AS series_reported,
    SUM(EXISTS (
        SELECT 1
        FROM SUBMISSION s2
        JOIN FUND_REPORTED_INFO f2 ON f2.ACCESSION_NUMBER = s2.ACCESSION_NUMBER
        WHERE s2.CIK = e.CIK
          AND s2.REPORT_ENDING_PERIOD = e.REPORT_ENDING_PERIOD
    ))                                    AS covered_by_other_filing
FROM empty e
GROUP BY report_year
ORDER BY report_year;