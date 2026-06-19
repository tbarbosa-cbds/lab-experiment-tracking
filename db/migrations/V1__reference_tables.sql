-- V1: Reference (lookup) tables.
--
-- Design choice: controlled vocabularies live in reference tables rather than
-- native PostgreSQL ENUMs. Reference tables can be seeded and amended with plain
-- DML (no ALTER TYPE / table rewrite), are trivially joinable for reporting, and
-- can carry metadata (display labels, ordering, terminal-state flags). The cost is
-- an extra join and a foreign key per usage, which is cheap and explicit.

-- Roles a researcher can hold within the lab. Grows over time, so it is data.
CREATE TABLE researcher_role (
    code        text PRIMARY KEY,
    label       text NOT NULL,
    description text
);

-- Lifecycle states for a project. `sort_order` drives display; `is_terminal`
-- marks states from which the entity does not normally progress further.
CREATE TABLE project_status (
    code        text PRIMARY KEY,
    label       text NOT NULL,
    sort_order  int  NOT NULL,
    is_terminal boolean NOT NULL DEFAULT false
);

-- Lifecycle states for an experiment.
CREATE TABLE experiment_status (
    code        text PRIMARY KEY,
    label       text NOT NULL,
    sort_order  int  NOT NULL,
    is_terminal boolean NOT NULL DEFAULT false
);

-- Kind of physical specimen (blood, tissue, chemical compound, soil, ...).
CREATE TABLE sample_type (
    code        text PRIMARY KEY,
    label       text NOT NULL,
    description text
);

-- The three shapes a measurement value can take. This is the discriminator that
-- drives the typed-supertype design in V5. New *techniques* become new
-- measurement_type rows; this set of value shapes is deliberately closed.
CREATE TABLE measurement_value_kind (
    code text PRIMARY KEY  -- 'numeric' | 'categorical' | 'text'
);

-- Seed the closed value-kind vocabulary up front: the schema in V5 references it.
INSERT INTO measurement_value_kind (code) VALUES
    ('numeric'),
    ('categorical'),
    ('text');
