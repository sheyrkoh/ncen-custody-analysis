-- 03_primary_custodians.sql
--
-- Builds primary_custodians: who custodies each fund in each report year.
-- One row per fund-year per assigned custodian group, with a weight.
-- Weights for a fund-year always add up to 1, so:
--   fund count share = SUM(weight)
--   asset share      = SUM(weight * net_assets)   (net_assets from clean_filings)
--
-- Main custodian candidates: IS_SUB_CUSTODIAN = 'N' and custody type Bank
-- (17(f)(1)) or Self (17f-2), mapped to groups with custodian_map
-- (02_custodian_map.sql). Repeated rows for the same group (e.g. a fund
-- listing BNY SA/NV once per European country) count once.
--
-- Rules, in order (assign_rule column):
--   override       fund family's own documents name a primary custodian
--                  (custodian_overrides, each row with a source)
--   single         exactly one group, a bank
--   bank_preferred one bank group plus non-banks: the bank gets weight 1
--   equal_split    two or more bank groups: each gets 1/n. N-CEN does not
--                  say how a fund's assets are divided between custodians
--   non_bank_only  only non-banks listed: split equally between them
--   none           no candidate at all: group 'None identified'
--
-- custodian_set lists the assigned groups in alphabetical order
-- (e.g. 'JPMorgan + State Street'). Phase 5 uses it to detect switches.
--
-- Checks: sql/00_primary_custodian_checks.sql


-- ------------------------------------------------------------------
-- 1. Overrides, sourced from fund documents
-- ------------------------------------------------------------------

DROP TABLE IF EXISTS custodian_overrides;

CREATE TABLE custodian_overrides (
    cik              TEXT PRIMARY KEY,   -- registrant CIK, as in clean_filings
    registrant_name  TEXT NOT NULL,
    primary_group    TEXT NOT NULL,
    source           TEXT NOT NULL,
    note             TEXT
);

INSERT INTO custodian_overrides (cik, registrant_name, primary_group, source, note) VALUES
    ('0000097098',
     'BlackRock Liquidity Funds',
     'JPMorgan',
     'https://www.sec.gov/Archives/edgar/data/0000097098/000119312517201572/d409584d497.htm',
     'SAI supplement, June 2017: JPMorgan holds and settles all fund assets; BNY holds certain cash assets only. Assumed unchanged for 2019-2025.');

-- Checked but not overridden: Vanguard CMT Funds (SAI names BNY and
-- JPMorgan as joint custodians, no primary) and Fidelity Hereford Street
-- Trust (custody agreements with both banks, differing by fund). These
-- keep the equal split.


-- ------------------------------------------------------------------
-- 2. The assignment table
-- ------------------------------------------------------------------

DROP TABLE IF EXISTS primary_custodians;

CREATE TABLE primary_custodians AS
WITH cand AS (
    -- main custodian candidates, mapped to groups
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
),
cand_groups AS (
    -- one row per fund-year and group; a group counts as a bank if any
    -- of its rows is a bank (e.g. JPMorgan bank + J.P. Morgan Securities)
    SELECT
        fund_key,
        report_year,
        custodian_group,
        MAX(category = 'bank') AS is_bank
    FROM cand
    GROUP BY fund_key, report_year, custodian_group
),
counts AS (
    -- every fund-year, including those with no candidate
    SELECT
        cf.fund_key,
        cf.report_year,
        cf.CIK,
        COUNT(g.custodian_group)   AS n_groups,
        COALESCE(SUM(g.is_bank), 0) AS n_bank_groups
    FROM clean_filings cf
    LEFT JOIN cand_groups g
      ON g.fund_key = cf.fund_key
     AND g.report_year = cf.report_year
    GROUP BY cf.fund_key, cf.report_year, cf.CIK
),
override_hits AS (
    -- fund-years of an overridden family that do list the primary bank
    SELECT
        c.fund_key,
        c.report_year,
        o.primary_group
    FROM counts c
    JOIN custodian_overrides o
      ON o.cik = c.CIK
    JOIN cand_groups g
      ON g.fund_key = c.fund_key
     AND g.report_year = c.report_year
     AND g.custodian_group = o.primary_group
     AND g.is_bank = 1
),
assigned AS (
    -- override
    SELECT
        h.fund_key,
        h.report_year,
        h.primary_group  AS custodian_group,
        1.0              AS weight,
        'override'       AS assign_rule
    FROM override_hits h

    UNION ALL

    -- bank groups: single, bank_preferred or equal_split
    SELECT
        g.fund_key,
        g.report_year,
        g.custodian_group,
        1.0 / c.n_bank_groups,
        CASE
            WHEN c.n_bank_groups > 1 THEN 'equal_split'
            WHEN c.n_groups > 1      THEN 'bank_preferred'
            ELSE 'single'
        END
    FROM cand_groups g
    JOIN counts c
      ON c.fund_key = g.fund_key
     AND c.report_year = g.report_year
    WHERE g.is_bank = 1
      AND NOT EXISTS (
            SELECT 1
            FROM override_hits h
            WHERE h.fund_key = g.fund_key
              AND h.report_year = g.report_year
          )

    UNION ALL

    -- only non-banks listed
    SELECT
        g.fund_key,
        g.report_year,
        g.custodian_group,
        1.0 / c.n_groups,
        'non_bank_only'
    FROM cand_groups g
    JOIN counts c
      ON c.fund_key = g.fund_key
     AND c.report_year = g.report_year
    WHERE c.n_bank_groups = 0

    UNION ALL

    -- nothing listed
    SELECT
        c.fund_key,
        c.report_year,
        'None identified',
        1.0,
        'none'
    FROM counts c
    WHERE c.n_groups = 0
),
sets AS (
    -- assigned groups in alphabetical order, e.g. 'JPMorgan + State Street'
    SELECT
        fund_key,
        report_year,
        GROUP_CONCAT(custodian_group, ' + ') AS custodian_set
    FROM (
        SELECT fund_key, report_year, custodian_group
        FROM assigned
        ORDER BY fund_key, report_year, custodian_group
    )
    GROUP BY fund_key, report_year
)
SELECT
    a.fund_key,
    a.report_year,
    a.custodian_group,
    a.weight,
    a.assign_rule,
    s.custodian_set
FROM assigned a
JOIN sets s
  ON s.fund_key = a.fund_key
 AND s.report_year = a.report_year;

-- Fails if a fund-year gets the same group twice.
CREATE UNIQUE INDEX idx_primary_custodians_fund_year_group
    ON primary_custodians (fund_key, report_year, custodian_group);
