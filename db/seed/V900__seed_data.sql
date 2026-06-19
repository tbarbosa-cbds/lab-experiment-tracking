-- V900: Seed data.
--
-- Lives in a separate Flyway location (db/seed) so a schema-only deployment can
-- skip it by dropping that location from docker-compose. It contains:
--   (a) this lab's measurement-technique catalog (operational content), and
--   (b) a scenario that exercises every interesting part of the model:
--       - a project with multiple researchers,
--       - experiments that reference earlier experiments (a 3-deep chain),
--       - a sample used across multiple experiments,
--       - measurements of all three kinds, including one with no sample.
--
-- All foreign keys are resolved by natural key (email / code / title) via
-- subqueries, so the file never hard-codes a surrogate id.

-- ---------------------------------------------------------------------------
-- Measurement-technique catalog
-- ---------------------------------------------------------------------------
INSERT INTO measurement_type (code, label, value_kind, unit) VALUES
    ('microbial_activity',   'Microbial Activity',     'numeric',     'CFU/g'),
    ('ph',                   'pH',                     'numeric',     'pH'),
    ('concentration',        'Concentration',          'numeric',     'mg/L'),
    ('temperature',          'Temperature',            'numeric',     'degC'),
    ('contamination_result', 'Contamination Result',   'categorical', NULL),
    ('qc_outcome',           'QC Outcome',             'categorical', NULL),
    ('observation',          'Free-text Observation',  'text',        NULL);

INSERT INTO measurement_category_option (measurement_type_id, code, label, sort_order)
SELECT mt.id, v.code, v.label, v.sort_order
FROM measurement_type mt
JOIN (VALUES
        ('contamination_result', 'positive', 'Positive', 1),
        ('contamination_result', 'negative', 'Negative', 2),
        ('qc_outcome',           'pass',     'Pass',     1),
        ('qc_outcome',           'fail',     'Fail',     2)
     ) AS v(type_code, code, label, sort_order)
  ON v.type_code = mt.code;

-- ---------------------------------------------------------------------------
-- Researchers
-- ---------------------------------------------------------------------------
INSERT INTO researcher (full_name, email, phone, role_code) VALUES
    ('Dr. Alice Moreira', 'alice.moreira@lab.example',  '+55 11 90000-0001', 'principal_investigator'),
    ('Bruno Santos',      'bruno.santos@lab.example',   '+55 11 90000-0002', 'graduate_student'),
    ('Carla Nakamura',    'carla.nakamura@lab.example', '+55 11 90000-0003', 'lab_technician'),
    ('Diego Ferreira',    'diego.ferreira@lab.example', '+55 11 90000-0004', 'postdoc'),
    ('Erin Wallace',      'erin.wallace@lab.example',   NULL,                'research_assistant');

-- ---------------------------------------------------------------------------
-- Projects
-- ---------------------------------------------------------------------------
INSERT INTO project (title, description, status_code) VALUES
    ('Soil Microbiome Remediation',
     'Evaluating bioremediation strategies for hydrocarbon-contaminated soil.',
     'active'),
    ('Compound X Toxicity Screening',
     'Dose-response screening of Compound X cytotoxicity in human samples.',
     'planning');

-- Collaborations: Project 1 has THREE researchers (multi-researcher requirement).
INSERT INTO project_researcher (project_id, researcher_id)
SELECT p.id, r.id
FROM project p
JOIN (VALUES
        ('Soil Microbiome Remediation',   'alice.moreira@lab.example'),
        ('Soil Microbiome Remediation',   'bruno.santos@lab.example'),
        ('Soil Microbiome Remediation',   'carla.nakamura@lab.example'),
        ('Compound X Toxicity Screening', 'diego.ferreira@lab.example'),
        ('Compound X Toxicity Screening', 'erin.wallace@lab.example'),
        ('Compound X Toxicity Screening', 'alice.moreira@lab.example')
     ) AS v(project_title, email) ON v.project_title = p.title
JOIN researcher r ON r.email = v.email;

-- ---------------------------------------------------------------------------
-- Samples (SOIL-0002 and SOIL-0003 are each reused across two experiments)
-- ---------------------------------------------------------------------------
INSERT INTO sample (sample_code, sample_type_code, collected_at, storage_location) VALUES
    ('SOIL-0001', 'soil',  '2026-01-05 08:00+00', 'Freezer A, Shelf 2'),
    ('SOIL-0002', 'soil',  '2026-01-05 08:15+00', 'Freezer A, Shelf 2'),
    ('SOIL-0003', 'soil',  '2026-02-10 09:30+00', 'Freezer A, Shelf 3'),
    ('SOIL-0004', 'soil',  '2026-03-15 10:00+00', 'Freezer A, Shelf 3'),
    ('BLD-0001',  'blood', '2026-04-01 11:00+00', 'Fridge B, Rack 1'),
    ('TIS-0001',  'tissue','2026-04-01 11:10+00', 'Freezer C, Shelf 1');

-- ---------------------------------------------------------------------------
-- Experiments (E1 -> E2 -> E3 is a 3-deep follow-up chain)
-- ---------------------------------------------------------------------------
INSERT INTO experiment (project_id, parent_experiment_id, title, hypothesis, status_code, start_date, end_date)
SELECT (SELECT id FROM project WHERE title='Soil Microbiome Remediation'),
       NULL,
       'Baseline microbial activity in contaminated soil',
       'Contaminated soil shows depressed microbial activity relative to clean controls.',
       'completed', DATE '2026-01-06', DATE '2026-01-20';

INSERT INTO experiment (project_id, parent_experiment_id, title, hypothesis, status_code, start_date, end_date)
SELECT (SELECT id FROM project WHERE title='Soil Microbiome Remediation'),
       (SELECT id FROM experiment WHERE title='Baseline microbial activity in contaminated soil'),
       'Remediation treatment trial A',
       'Applying the bioremediation treatment increases microbial activity over baseline.',
       'completed', DATE '2026-02-11', DATE '2026-02-28';

INSERT INTO experiment (project_id, parent_experiment_id, title, hypothesis, status_code, start_date, end_date)
SELECT (SELECT id FROM project WHERE title='Soil Microbiome Remediation'),
       (SELECT id FROM experiment WHERE title='Remediation treatment trial A'),
       'Remediation treatment trial B (refined dose)',
       'A refined treatment dose further increases microbial activity without raising contaminant concentration.',
       'in_progress', DATE '2026-03-16', NULL;

INSERT INTO experiment (project_id, parent_experiment_id, title, hypothesis, status_code, start_date, end_date)
SELECT (SELECT id FROM project WHERE title='Compound X Toxicity Screening'),
       NULL,
       'Compound X cytotoxicity dose-response',
       'Compound X reduces cell viability in a dose-dependent manner.',
       'in_progress', DATE '2026-04-02', NULL;

-- ---------------------------------------------------------------------------
-- Experiment <-> Sample usage (SOIL-0002 in E1 & E2; SOIL-0003 in E2 & E3)
-- ---------------------------------------------------------------------------
INSERT INTO experiment_sample (experiment_id, sample_id)
SELECT e.id, s.id
FROM (VALUES
        ('Baseline microbial activity in contaminated soil', 'SOIL-0001'),
        ('Baseline microbial activity in contaminated soil', 'SOIL-0002'),
        ('Remediation treatment trial A',                    'SOIL-0002'),
        ('Remediation treatment trial A',                    'SOIL-0003'),
        ('Remediation treatment trial B (refined dose)',     'SOIL-0003'),
        ('Remediation treatment trial B (refined dose)',     'SOIL-0004'),
        ('Compound X cytotoxicity dose-response',            'BLD-0001'),
        ('Compound X cytotoxicity dose-response',            'TIS-0001')
     ) AS v(experiment_title, sample_code)
JOIN experiment e ON e.title = v.experiment_title
JOIN sample s     ON s.sample_code = v.sample_code;

-- ---------------------------------------------------------------------------
-- Measurements: all three kinds, plus one with no sample
-- ---------------------------------------------------------------------------

-- Helper note: each INSERT pulls measurement_type_id AND value_kind from the
-- catalog in the same row, so the denormalized value_kind is always correct.

-- Numeric measurements
INSERT INTO measurement (experiment_id, sample_id, measurement_type_id, value_kind, value_numeric, measured_at, notes)
SELECT e.id, s.id, mt.id, mt.value_kind, v.val, v.measured_at, v.notes
FROM (VALUES
        ('Baseline microbial activity in contaminated soil', 'SOIL-0001', 'microbial_activity', 1200::numeric, TIMESTAMPTZ '2026-01-10 09:00+00', 'Pre-treatment baseline.'),
        ('Baseline microbial activity in contaminated soil', 'SOIL-0002', 'ph',                  6.2::numeric,  TIMESTAMPTZ '2026-01-10 09:05+00', NULL),
        ('Remediation treatment trial A',                    'SOIL-0002', 'microbial_activity', 3400::numeric, TIMESTAMPTZ '2026-02-20 14:00+00', 'Post-treatment, day 9.'),
        ('Remediation treatment trial B (refined dose)',     'SOIL-0003', 'concentration',       12.5::numeric, TIMESTAMPTZ '2026-03-20 10:30+00', 'Residual contaminant concentration.'),
        ('Compound X cytotoxicity dose-response',            'BLD-0001',  'temperature',         37.0::numeric, TIMESTAMPTZ '2026-04-03 11:00+00', 'Incubation temperature.'),
        ('Compound X cytotoxicity dose-response',            'TIS-0001',  'concentration',       0.85::numeric, TIMESTAMPTZ '2026-04-03 11:30+00', 'Compound X dose level.')
     ) AS v(experiment_title, sample_code, type_code, val, measured_at, notes)
JOIN experiment e        ON e.title = v.experiment_title
JOIN sample s            ON s.sample_code = v.sample_code
JOIN measurement_type mt ON mt.code = v.type_code;

-- Categorical measurements (value resolved to an allowed option for the type)
INSERT INTO measurement (experiment_id, sample_id, measurement_type_id, value_kind, value_category_option_id, measured_at, notes)
SELECT e.id, s.id, mt.id, mt.value_kind,
       (SELECT co.id FROM measurement_category_option co
         WHERE co.measurement_type_id = mt.id AND co.code = v.option_code),
       v.measured_at, v.notes
FROM (VALUES
        ('Baseline microbial activity in contaminated soil', 'SOIL-0001', 'contamination_result', 'positive', TIMESTAMPTZ '2026-01-10 09:10+00', 'Contamination confirmed.'),
        ('Remediation treatment trial B (refined dose)',     'SOIL-0004', 'qc_outcome',           'pass',     TIMESTAMPTZ '2026-03-20 10:45+00', 'Sample QC passed.')
     ) AS v(experiment_title, sample_code, type_code, option_code, measured_at, notes)
JOIN experiment e        ON e.title = v.experiment_title
JOIN sample s            ON s.sample_code = v.sample_code
JOIN measurement_type mt ON mt.code = v.type_code;

-- A categorical measurement with NO sample (sample_id is nullable by design:
-- an instrument-level QC check not tied to a specific specimen).
INSERT INTO measurement (experiment_id, sample_id, measurement_type_id, value_kind, value_category_option_id, measured_at, notes)
SELECT e.id, NULL, mt.id, mt.value_kind,
       (SELECT co.id FROM measurement_category_option co
         WHERE co.measurement_type_id = mt.id AND co.code = 'fail'),
       TIMESTAMPTZ '2026-04-03 08:00+00', 'Instrument calibration QC for the run.'
FROM experiment e
JOIN measurement_type mt ON mt.code = 'qc_outcome'
WHERE e.title = 'Compound X cytotoxicity dose-response';

-- Free-text measurements
INSERT INTO measurement (experiment_id, sample_id, measurement_type_id, value_kind, value_text, measured_at, notes)
SELECT e.id, s.id, mt.id, mt.value_kind, v.txt, v.measured_at, NULL
FROM (VALUES
        ('Remediation treatment trial A',         'SOIL-0003', 'observation', 'Visible reduction in contaminant odor after 48h.', TIMESTAMPTZ '2026-02-22 16:00+00'),
        ('Compound X cytotoxicity dose-response', 'BLD-0001',  'observation', 'Cell viability appeared reduced at higher doses.',  TIMESTAMPTZ '2026-04-04 09:00+00')
     ) AS v(experiment_title, sample_code, type_code, txt, measured_at)
JOIN experiment e        ON e.title = v.experiment_title
JOIN sample s            ON s.sample_code = v.sample_code
JOIN measurement_type mt ON mt.code = v.type_code;
