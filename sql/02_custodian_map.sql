-- 02_custodian_map.sql
--
-- Maps every raw (custodian name, LEI) pair that can be a main custodian
-- to a standard custodian group and a category (bank or non-bank).
--
-- Groups: BNY, State Street, JPMorgan, Citi, BBH, Northern Trust,
--         U.S. Bank, UMB, Other
--
-- Method:
--   1. Name rules: LIKE patterns on UPPER(TRIM(name)). Lowest priority
--      number wins. If a name rule matches, it decides the group.
--   2. LEI rules: only LEIs verified on GLEIF (Dec 2026). Used when no
--      name rule matches.
--   3. Anything still unmatched goes to Other / bank, reviewed in checks.
--
-- Why the name comes first: filers enter wrong LEIs. NatWest's and the
-- Bundesbank's LEIs appear next to "The Bank of New York Mellon SA/NV",
-- BNY's LEI appears with a typo, and where LEI and name both match a rule
-- but disagree, the name was right every time we looked (e.g. a fund
-- listing BNY and BBH with the two LEIs swapped, State Street's name with
-- U.S. Bank's LEI, JPMorgan Chase Bank's name with J.P. Morgan
-- Securities' LEI). These rows are flagged in lei_conflict.
--
-- Scope: custodian rows that can be a main custodian, i.e.
--   IS_SUB_CUSTODIAN = 'N' and custody type Bank (17(f)(1)) or Self (17f-2).
--   Step 3 (03_primary_custodians.sql) uses the same filter.
--
-- Output: custodian_map, one row per distinct raw (name, LEI) pair.
-- Checks: sql/00_custodian_map_checks.sql


-- ------------------------------------------------------------------
-- 1. LEI rules (verified on GLEIF)
-- ------------------------------------------------------------------

DROP TABLE IF EXISTS custodian_lei_rules;

CREATE TABLE custodian_lei_rules (
    lei              TEXT PRIMARY KEY,
    custodian_group  TEXT NOT NULL,
    category         TEXT NOT NULL,   -- 'bank' or 'non-bank'
    gleif_name       TEXT NOT NULL    -- legal name on GLEIF
);

INSERT INTO custodian_lei_rules (lei, custodian_group, category, gleif_name) VALUES
    -- main custody banks
    ('571474TGEMMWANRLN572', 'State Street',   'bank',     'State Street Bank and Trust Company'),
    ('HPFHU0OQ28E4N0NFVK49', 'BNY',            'bank',     'The Bank of New York Mellon'),
    ('7H6GLXDRUGQFU57RNE97', 'JPMorgan',       'bank',     'JPMorgan Chase Bank, National Association'),
    ('6BYL5QZYBDK8S7L73M02', 'U.S. Bank',      'bank',     'U.S. Bank National Association'),
    ('5493006KMX1VFTPYPW14', 'BBH',            'bank',     'Brown Brothers Harriman & Co.'),
    ('6PTKHDJ8HDUF78PFWH30', 'Northern Trust', 'bank',     'The Northern Trust Company'),
    ('E57ODZWZ7FF32TWEFA76', 'Citi',           'bank',     'Citibank, National Association'),
    ('VNOO6EITDJ2YUEBMSZ83', 'UMB',            'bank',     'UMB Bank, National Association'),
    -- other entities in the same groups
    ('MMYX0N4ZEZ13Z4XCG897', 'BNY',            'bank',     'The Bank of New York Mellon (Brussels, i.e. BNY SA/NV)'),
    ('WFLLPEPC7FZXENRZV188', 'BNY',            'bank',     'The Bank of New York Mellon Corporation (parent)'),
    ('4EP6JBYBTPTQ47LZOB67', 'BNY',            'bank',     'BNY Mellon, National Association'),
    ('N1GZ7BBF3NP8GI976H15', 'U.S. Bank',      'bank',     'U.S. Bancorp (parent)'),
    ('549300MGEH3N3CUCV828', 'UMB',            'bank',     'UMB Financial Corporation (parent)'),
    ('ZBUT11V806EZRVTWT807', 'JPMorgan',       'non-bank', 'J.P. Morgan Securities LLC (broker-dealer)');


-- ------------------------------------------------------------------
-- 2. Name rules (applied to UPPER(TRIM(name)))
-- ------------------------------------------------------------------
-- Priority 10: specific exceptions and non-banks, checked first.
-- Priority 20: the bank groups.
-- Patterns are deliberately specific:
--   not '%MORGAN%'  (would catch Morgan Stanley)
--   not '%CITI%'    (would catch Citizens and others)

DROP TABLE IF EXISTS custodian_name_rules;

CREATE TABLE custodian_name_rules (
    rule_id          INTEGER PRIMARY KEY,
    pattern          TEXT NOT NULL,
    custodian_group  TEXT NOT NULL,
    category         TEXT NOT NULL,
    priority         INTEGER NOT NULL
);

INSERT INTO custodian_name_rules (pattern, custodian_group, category, priority) VALUES
    -- non-banks and exceptions
    ('%J.P. MORGAN SECURITIES%',   'JPMorgan', 'non-bank', 10),
    ('%JP MORGAN SECURITIES%',     'JPMorgan', 'non-bank', 10),
    ('%FRANKLIN TEMPLETON%',       'Other',    'non-bank', 10),  -- transfer agent
    ('%GOLDMAN SACHS%',            'Other',    'non-bank', 10),
    ('%SCHWAB%',                   'Other',    'non-bank', 10),
    ('%MORGAN STANLEY%',           'Other',    'non-bank', 10),
    ('%EMPOWER%',                  'Other',    'non-bank', 10),
    ('%GREAT-WEST%',               'Other',    'non-bank', 10),  -- Empower's former name
    ('%GREAT WEST%',               'Other',    'non-bank', 10),
    ('%INTERACTIVE BROKERS%',      'Other',    'non-bank', 10),
    ('%JEFFERIES%',                'Other',    'non-bank', 10),
    ('%INSPIRA%',                  'Other',    'non-bank', 10),  -- trust company
    ('%MILLENNIUM TRUST%',         'Other',    'non-bank', 10),
    ('%MILLENIUM TRUST%',          'Other',    'non-bank', 10),  -- misspelling in the data
    ('%FUNDRISE%',                 'Other',    'non-bank', 10),  -- a fund listing itself
    ('%DAXOR%',                    'Other',    'non-bank', 10),  -- a fund listing itself
    ('%SECURITIES, LLC%',          'Other',    'non-bank', 15),  -- broker-dealers (after J.P. Morgan Securities)
    ('%SECURITIES LLC%',           'Other',    'non-bank', 15),

    -- bank groups
    ('%STATE STREET%',             'State Street',   'bank', 20),
    ('%BANK OF NEW YORK%',         'BNY',            'bank', 20),
    ('%BNY%',                      'BNY',            'bank', 20),
    ('%JPMORGAN%',                 'JPMorgan',       'bank', 20),
    ('%J.P. MORGAN%',              'JPMorgan',       'bank', 20),
    ('%JP MORGAN%',                'JPMorgan',       'bank', 20),
    ('%BROWN BROTHERS%',           'BBH',            'bank', 20),
    ('%CITIBANK%',                 'Citi',           'bank', 20),
    ('%CITIGROUP%',                'Citi',           'bank', 20),
    ('%NORTHERN TRUST%',           'Northern Trust', 'bank', 20),
    ('%U.S. BANK%',                'U.S. Bank',      'bank', 20),
    ('%U.S BANK%',                 'U.S. Bank',      'bank', 20),
    ('%US BANK%',                  'U.S. Bank',      'bank', 20),
    ('%USBANK%',                   'U.S. Bank',      'bank', 20),
    ('%U.S. BANCORP%',             'U.S. Bank',      'bank', 20),
    ('%U.S BANCORP%',              'U.S. Bank',      'bank', 20),
    ('%US BANCORP%',               'U.S. Bank',      'bank', 20),
    ('UMB %',                      'UMB',            'bank', 20),
    ('%UMB BANK%',                 'UMB',            'bank', 20),
    ('%UMB FIN%',                  'UMB',            'bank', 20);


-- ------------------------------------------------------------------
-- 3. The map: one row per distinct raw (name, LEI) pair
-- ------------------------------------------------------------------

DROP TABLE IF EXISTS custodian_map;

CREATE TABLE custodian_map AS
WITH raw_pairs AS (
    -- every distinct (name, LEI) among possible main custodians
    SELECT DISTINCT
        CUSTODIAN_NAME  AS raw_name,
        CUSTODIAN_LEI   AS raw_lei
    FROM CUSTODIAN
    WHERE IS_SUB_CUSTODIAN = 'N'
      AND (CUSTODY_TYPE LIKE 'Bank%' OR CUSTODY_TYPE LIKE 'Self%')
),
name_matches AS (
    -- every name rule that matches each pair, best rule first
    SELECT
        p.raw_name,
        p.raw_lei,
        r.custodian_group,
        r.category,
        ROW_NUMBER() OVER (
            PARTITION BY p.raw_name, p.raw_lei
            ORDER BY r.priority, r.rule_id
        ) AS rn
    FROM raw_pairs p
    JOIN custodian_name_rules r
      ON UPPER(TRIM(p.raw_name)) LIKE r.pattern
),
combined AS (
    SELECT
        p.raw_name,
        p.raw_lei,
        UPPER(TRIM(p.raw_name))  AS name_clean,
        l.custodian_group        AS lei_group,
        l.category               AS lei_category,
        n.custodian_group        AS name_group,
        n.category               AS name_category
    FROM raw_pairs p
    LEFT JOIN custodian_lei_rules l
           ON l.lei = p.raw_lei
    LEFT JOIN name_matches n
           ON n.raw_name = p.raw_name
          AND n.raw_lei  = p.raw_lei
          AND n.rn = 1
)
SELECT
    raw_name,
    raw_lei,
    name_clean,
    lei_group,
    lei_category,
    name_group,
    name_category,
    COALESCE(name_group, lei_group, 'Other')      AS custodian_group,
    COALESCE(name_category, lei_category, 'bank') AS category,
    CASE
        WHEN name_group IS NOT NULL THEN 'name'
        WHEN lei_group  IS NOT NULL THEN 'lei'
        ELSE 'unmapped'
    END                                           AS match_method,
    CASE
        WHEN name_group IS NOT NULL
         AND lei_group  IS NOT NULL
         AND (name_group <> lei_group OR name_category <> lei_category)
        THEN 1 ELSE 0
    END                                           AS lei_conflict
FROM combined;

-- Step 3 joins CUSTODIAN to the map on the exact raw values.
CREATE UNIQUE INDEX idx_custodian_map_pair
    ON custodian_map (raw_name, raw_lei);