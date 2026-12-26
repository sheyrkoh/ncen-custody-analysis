WITH cand AS (
    -- distinct (fund-year, group) pairs among main custodian candidates
    SELECT DISTINCT
        cf.fund_key,
        cf.report_year,
        m.custodian_group,
        m.category
    FROM clean_filings cf
    JOIN CUSTODIAN c
      ON c.FUND_ID = cf.FUND_ID
    JOIN custodian_map m
      ON m.raw_name = c.CUSTODIAN_NAME
     AND m.raw_lei  = c.CUSTODIAN_LEI
    WHERE c.IS_SUB_CUSTODIAN = 'N'
      AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
      AND cf.report_year BETWEEN '2019' AND '2025'
),
per_fund_year AS (
    SELECT
        cf.fund_key,
        cf.report_year,
        cf.net_assets,
        COUNT(DISTINCT c.custodian_group)                                  AS n_groups,
        COUNT(DISTINCT CASE WHEN c.category = 'bank'
                            THEN c.custodian_group END)                    AS n_bank_groups,
        MIN(CASE WHEN c.category = 'bank' THEN c.custodian_group END) || ' + ' ||
        MAX(CASE WHEN c.category = 'bank' THEN c.custodian_group END)      AS bank_pair
    FROM clean_filings cf
    LEFT JOIN cand c
      ON c.fund_key = cf.fund_key
     AND c.report_year = cf.report_year
    WHERE cf.report_year BETWEEN '2019' AND '2025'
    GROUP BY cf.fund_key, cf.report_year, cf.net_assets
)
SELECT
    bank_pair,
    COUNT(*)                          AS fund_years,
    ROUND(SUM(net_assets) / 1e12, 2)  AS assets_tn
FROM per_fund_year
WHERE n_bank_groups = 2
GROUP BY bank_pair
ORDER BY SUM(net_assets) DESC
LIMIT 15;

WITH cand AS (
    -- distinct (fund-year, group) pairs among main custodian candidates
    SELECT DISTINCT
        cf.fund_key,
        cf.report_year,
        m.custodian_group,
        m.category
    FROM clean_filings cf
    JOIN CUSTODIAN c
      ON c.FUND_ID = cf.FUND_ID
    JOIN custodian_map m
      ON m.raw_name = c.CUSTODIAN_NAME
     AND m.raw_lei  = c.CUSTODIAN_LEI
    WHERE c.IS_SUB_CUSTODIAN = 'N'
      AND (c.CUSTODY_TYPE LIKE 'Bank%' OR c.CUSTODY_TYPE LIKE 'Self%')
      AND cf.report_year BETWEEN '2019' AND '2025'
),
per_fund_year AS (
    SELECT
        cf.fund_key,
        cf.report_year,
        cf.REGISTRANT_NAME,
        cf.net_assets,
        COUNT(DISTINCT c.custodian_group)                                  AS n_groups,
        COUNT(DISTINCT CASE WHEN c.category = 'bank'
                            THEN c.custodian_group END)                    AS n_bank_groups,
        MIN(CASE WHEN c.category = 'bank' THEN c.custodian_group END) || ' + ' ||
        MAX(CASE WHEN c.category = 'bank' THEN c.custodian_group END)      AS bank_pair
    FROM clean_filings cf
    LEFT JOIN cand c
      ON c.fund_key = cf.fund_key
     AND c.report_year = cf.report_year
    WHERE cf.report_year BETWEEN '2019' AND '2025'
    GROUP BY cf.fund_key, cf.report_year, cf.REGISTRANT_NAME, cf.net_assets
)
SELECT
    bank_pair,
    REGISTRANT_NAME,
    COUNT(*)                          AS fund_years,
    ROUND(SUM(net_assets) / 1e9, 0)   AS assets_bn
FROM per_fund_year
WHERE n_bank_groups = 2
  AND bank_pair IN ('BNY + JPMorgan', 'JPMorgan + State Street')
GROUP BY bank_pair, REGISTRANT_NAME
ORDER BY SUM(net_assets) DESC
LIMIT 20;


-- 1. Weights add up to 1 for every fund-year: should return 0
SELECT COUNT(*) AS bad_fund_years
FROM (
    SELECT fund_key, report_year, SUM(weight) AS w
    FROM primary_custodians
    GROUP BY fund_key, report_year
)
WHERE ABS(w - 1) > 1e-9;

-- 2. Every fund-year is present: should be 103,742
SELECT COUNT(DISTINCT fund_key || report_year) FROM primary_custodians;

-- 3. By rule, 2019-2025: fund-years should total 89,507, assets $240.17tn
SELECT p.assign_rule,
       ROUND(SUM(p.weight), 0)                        AS fund_years,
       ROUND(SUM(p.weight * cf.net_assets) / 1e12, 2) AS assets_tn
FROM primary_custodians p
JOIN clean_filings cf
  ON cf.fund_key = p.fund_key
 AND cf.report_year = p.report_year
WHERE p.report_year BETWEEN '2019' AND '2025'
GROUP BY p.assign_rule
ORDER BY assets_tn DESC;

-- 4. The override: every row should be JPMorgan, weight 1
SELECT p.report_year, cf.FUND_NAME, p.custodian_group, p.weight,
       p.assign_rule, p.custodian_set
FROM primary_custodians p
JOIN clean_filings cf
  ON cf.fund_key = p.fund_key
 AND cf.report_year = p.report_year
WHERE cf.CIK = '0000097098'
ORDER BY p.report_year, cf.FUND_NAME;