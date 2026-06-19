-- V7: Read-side convenience views.
--
-- Not required by the brief. They're mostly here to show the polymorphic
-- measurement table is still easy to query, and they give the application a stable
-- read contract that hides the typed-column mechanics.

-- Flatten a measurement into a human-readable row, resolving the polymorphic value
-- into a single `display_value` plus the typed columns for programmatic use.
CREATE VIEW measurement_detail AS
SELECT
    m.id,
    e.id   AS experiment_id,
    e.title AS experiment_title,
    s.sample_code,
    mt.code  AS measurement_type,
    mt.label AS measurement_label,
    m.value_kind,
    m.value_numeric,
    mt.unit,
    co.code  AS category_code,
    co.label AS category_label,
    m.value_text,
    -- One column the UI can always render, regardless of value shape.
    CASE m.value_kind
        WHEN 'numeric'     THEN trim(to_char(m.value_numeric, 'FM999999990.######'))
                                || COALESCE(' ' || mt.unit, '')
        WHEN 'categorical' THEN co.label
        WHEN 'text'        THEN m.value_text
    END AS display_value,
    m.measured_at,
    m.notes
FROM measurement m
JOIN experiment e        ON e.id = m.experiment_id
JOIN measurement_type mt ON mt.id = m.measurement_type_id
LEFT JOIN sample s       ON s.id = m.sample_id
LEFT JOIN measurement_category_option co ON co.id = m.value_category_option_id;

-- One row per experiment with rolled-up counts and project/status context.
CREATE VIEW experiment_summary AS
SELECT
    e.id,
    e.title,
    p.id    AS project_id,
    p.title AS project_title,
    es.label AS status,
    e.parent_experiment_id,
    e.start_date,
    e.end_date,
    COUNT(DISTINCT xs.sample_id) AS sample_count,
    COUNT(DISTINCT m.id)         AS measurement_count
FROM experiment e
JOIN project p           ON p.id = e.project_id
JOIN experiment_status es ON es.code = e.status_code
LEFT JOIN experiment_sample xs ON xs.experiment_id = e.id
LEFT JOIN measurement m        ON m.experiment_id = e.id
GROUP BY e.id, e.title, p.id, p.title, es.label,
         e.parent_experiment_id, e.start_date, e.end_date;

-- One row per project with collaboration and activity counts.
CREATE VIEW project_overview AS
SELECT
    p.id,
    p.title,
    ps.label AS status,
    COUNT(DISTINCT pr.researcher_id) AS researcher_count,
    COUNT(DISTINCT e.id)             AS experiment_count
FROM project p
JOIN project_status ps    ON ps.code = p.status_code
LEFT JOIN project_researcher pr ON pr.project_id = p.id
LEFT JOIN experiment e          ON e.project_id = p.id
GROUP BY p.id, p.title, ps.label;

-- Recursive follow-up lineage: for every experiment, its root ancestor and how
-- many follow-up hops deep it sits in the replication/iteration chain.
CREATE VIEW experiment_lineage AS
WITH RECURSIVE chain AS (
    SELECT id, parent_experiment_id, id AS root_experiment_id, 0 AS depth
    FROM experiment
    WHERE parent_experiment_id IS NULL
    UNION ALL
    SELECT e.id, e.parent_experiment_id, c.root_experiment_id, c.depth + 1
    FROM experiment e
    JOIN chain c ON e.parent_experiment_id = c.id
)
SELECT id AS experiment_id, root_experiment_id, depth
FROM chain;
