-- V4: Samples and their use across experiments.

-- Physical specimens. `sample_code` is the lab-assigned unique identifier (a
-- natural key) and is enforced unique; the surrogate id is what other tables
-- reference, so re-coding a sample never cascades.
CREATE TABLE sample (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sample_code      text NOT NULL,
    sample_type_code text NOT NULL REFERENCES sample_type(code),
    collected_at     timestamptz,
    storage_location text,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT sample_code_unique UNIQUE (sample_code),
    CONSTRAINT sample_code_not_blank CHECK (length(btrim(sample_code)) > 0)
);

-- Many-to-many: one experiment uses multiple samples, and one sample can be used
-- across multiple experiments. ON DELETE RESTRICT on the sample side: you cannot
-- discard a sample that an experiment's provenance still depends on.
CREATE TABLE experiment_sample (
    experiment_id bigint NOT NULL REFERENCES experiment(id) ON DELETE CASCADE,
    sample_id     bigint NOT NULL REFERENCES sample(id) ON DELETE RESTRICT,
    PRIMARY KEY (experiment_id, sample_id)
);
