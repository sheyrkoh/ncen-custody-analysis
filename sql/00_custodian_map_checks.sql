WITH main_cand AS (
    SELECT
        cf.fund_key,
        cf.report_year,
        cf.net_assets,
        c.CUSTODIAN_NAME,
        c.CUSTODIAN_LEI
    FROM clean_filings cf
    JOIN CUSTODIAN c ON c.FUND_ID = cf.FUND_ID
    WHERE c.IS_SUB_CUSTODIAN = 'N'
      AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
      AND cf.report_year BETWEEN '2019' AND '2025'
)
-- Query A: the overall picture
SELECT
    COUNT(*)                                                   AS cand_rows,
    COUNT(DISTINCT CUSTODIAN_LEI)                              AS distinct_leis,
    COUNT(DISTINCT CUSTODIAN_NAME)                             AS distinct_names,
    SUM(CUSTODIAN_LEI = 'N/A')                                 AS na_lei_rows,
    ROUND(SUM(CASE WHEN CUSTODIAN_LEI = 'N/A'
                   THEN net_assets END) / 1e12, 2)             AS na_lei_assets_tn,
    ROUND(SUM(net_assets) / 1e12, 2)                           AS total_assets_tn
FROM main_cand;

WITH main_cand AS (
    SELECT
        cf.fund_key,
        cf.report_year,
        cf.net_assets,
        c.CUSTODIAN_NAME,
        c.CUSTODIAN_LEI
    FROM clean_filings cf
    JOIN CUSTODIAN c ON c.FUND_ID = cf.FUND_ID
    WHERE c.IS_SUB_CUSTODIAN = 'N'
      AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
      AND cf.report_year BETWEEN '2019' AND '2025'
)
SELECT
    CUSTODIAN_LEI,
    COUNT(DISTINCT fund_key || report_year)   AS fund_years,
    ROUND(SUM(net_assets) / 1e12, 2)          AS assets_tn,
    COUNT(DISTINCT CUSTODIAN_NAME)            AS n_names,
    MIN(CUSTODIAN_NAME)                       AS example_name
FROM main_cand
GROUP BY CUSTODIAN_LEI
ORDER BY SUM(net_assets) DESC
LIMIT 30;

SELECT
    cf.report_year,
    cf.REGISTRANT_NAME,
    cf.FUND_NAME,
    ROUND(cf.net_assets / 1e9, 1)  AS assets_bn,
    c.CUSTODY_TYPE,
    c.COUNTRY,
    (SELECT GROUP_CONCAT(TRIM(c2.CUSTODIAN_NAME), ' | ')
       FROM CUSTODIAN c2
      WHERE c2.FUND_ID = cf.FUND_ID
        AND c2.IS_SUB_CUSTODIAN = 'N'
        AND (c2.CUSTODY_TYPE LIKE 'Bank%' OR c2.CUSTODY_TYPE LIKE 'Self%')
    )                              AS all_candidates
FROM clean_filings cf
JOIN CUSTODIAN c ON c.FUND_ID = cf.FUND_ID
WHERE c.CUSTODIAN_LEI = 'MMYX0N4ZEZ13Z4XCG897'
  AND c.IS_SUB_CUSTODIAN = 'N'
  AND cf.report_year BETWEEN '2019' AND '2025'
ORDER BY cf.net_assets DESC
LIMIT 25;

WITH main_cand AS (
    SELECT
        cf.fund_key,
        cf.report_year,
        cf.net_assets,
        c.CUSTODIAN_NAME,
        c.CUSTODIAN_LEI
    FROM clean_filings cf
    JOIN CUSTODIAN c ON c.FUND_ID = cf.FUND_ID
    WHERE c.IS_SUB_CUSTODIAN = 'N'
      AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
      AND cf.report_year BETWEEN '2019' AND '2025'
)
SELECT
    UPPER(TRIM(CUSTODIAN_NAME))                AS name_clean,
    COUNT(DISTINCT fund_key || report_year)    AS fund_years,
    ROUND(SUM(net_assets) / 1e12, 2)           AS assets_tn
FROM main_cand
WHERE CUSTODIAN_LEI = 'N/A'
GROUP BY name_clean
ORDER BY SUM(net_assets) DESC
LIMIT 40;

-- Check 1: how each raw pair was matched
SELECT match_method, COUNT(*) AS pairs
FROM custodian_map
GROUP BY match_method;

-- Check 2: coverage by group, 2019-2025
-- (each fund-year counted once per group, so repeated rows like the
--  Vanguard BNY SA/NV ones don't inflate the totals)
WITH cand AS (
    SELECT DISTINCT
        cf.fund_key, cf.report_year, cf.net_assets,
        m.custodian_group, m.category, m.match_method
    FROM clean_filings cf
    JOIN CUSTODIAN c
      ON c.FUND_ID = cf.FUND_ID
    JOIN custodian_map m
      ON m.raw_name = c.CUSTODIAN_NAME
     AND m.raw_lei  = c.CUSTODIAN_LEI
    WHERE c.IS_SUB_CUSTODIAN = 'N'
      AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
      AND cf.report_year BETWEEN '2019' AND '2025'
)
SELECT custodian_group, category, match_method,
       COUNT(*)                         AS fund_years,
       ROUND(SUM(net_assets) / 1e12, 2) AS assets_tn
FROM cand
GROUP BY custodian_group, category, match_method
ORDER BY SUM(net_assets) DESC;

-- Check 3: LEI and name disagree
SELECT raw_name, raw_lei, lei_group, lei_category, name_group, name_category
FROM custodian_map
WHERE lei_group IS NOT NULL
  AND name_group IS NOT NULL
  AND (lei_group <> name_group OR lei_category <> name_category);

-- Check 4: biggest unmapped names (these become Other / bank)
SELECT name_clean, COUNT(*) AS pairs
FROM custodian_map
WHERE match_method = 'unmapped'
GROUP BY name_clean
ORDER BY pairs DESC
LIMIT 30;

-- Check 5: how the conflict rows resolve now
SELECT raw_name, raw_lei, lei_group, name_group, custodian_group, category
FROM custodian_map
WHERE lei_conflict = 1;