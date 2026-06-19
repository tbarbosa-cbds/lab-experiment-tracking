-- V8: Controlled-vocabulary reference data.
--
-- These rows are part of the schema contract: the application's lifecycle logic
-- assumes these codes exist, so they ship with the migrations (not the seed) and
-- are present even in a schema-only / production deployment. This lab's specific
-- measurement-technique catalog, by contrast, lives in the seed because it is
-- operational content the lab owns and grows.

INSERT INTO researcher_role (code, label, description) VALUES
    ('principal_investigator', 'Principal Investigator', 'Leads projects and is accountable for research direction.'),
    ('lab_technician',         'Lab Technician',         'Runs experiments and operates instrumentation.'),
    ('graduate_student',       'Graduate Student',       'Conducts research under supervision.'),
    ('postdoc',                'Postdoctoral Researcher','Independent researcher, post-PhD.'),
    ('research_assistant',     'Research Assistant',     'Supports experiment execution and data collection.');

INSERT INTO project_status (code, label, sort_order, is_terminal) VALUES
    ('planning',  'Planning',  1, false),
    ('active',    'Active',    2, false),
    ('completed', 'Completed', 3, true),
    ('cancelled', 'Cancelled', 4, true);

INSERT INTO experiment_status (code, label, sort_order, is_terminal) VALUES
    ('draft',      'Draft',      1, false),
    ('in_progress','In Progress',2, false),
    ('completed',  'Completed',  3, true),
    ('aborted',    'Aborted',    4, true);

INSERT INTO sample_type (code, label, description) VALUES
    ('blood',             'Blood',             'Whole blood or blood-derived specimen.'),
    ('tissue',            'Tissue',            'Biopsy or tissue specimen.'),
    ('chemical_compound', 'Chemical Compound', 'Synthesized or reagent chemical compound.'),
    ('soil',              'Soil',              'Environmental soil sample.'),
    ('water',             'Water',             'Environmental or treated water sample.');
