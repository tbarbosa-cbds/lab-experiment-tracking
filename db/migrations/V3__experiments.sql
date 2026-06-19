-- V3: Experiments.

-- Each experiment belongs to exactly one project (NOT NULL FK). An experiment may
-- be a follow-up to a single earlier experiment via a self-reference, forming a
-- replication/iteration chain (a tree). If the lab ever needs an experiment to
-- build on *several* predecessors, this becomes a join table; see README.
CREATE TABLE experiment (
    id                   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    project_id           bigint NOT NULL REFERENCES project(id) ON DELETE RESTRICT,
    parent_experiment_id bigint REFERENCES experiment(id) ON DELETE SET NULL,
    title                text NOT NULL,
    hypothesis           text,
    status_code          text NOT NULL REFERENCES experiment_status(code),
    start_date           date,
    end_date             date,
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT experiment_title_not_blank CHECK (length(btrim(title)) > 0),
    -- An experiment cannot be its own follow-up.
    CONSTRAINT experiment_not_self_parent CHECK (parent_experiment_id <> id),
    -- If both dates are present, the experiment cannot end before it starts.
    CONSTRAINT experiment_dates_ordered CHECK (
        start_date IS NULL OR end_date IS NULL OR end_date >= start_date
    )
);
