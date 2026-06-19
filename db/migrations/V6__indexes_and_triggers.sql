-- V6: Performance indexes and updated_at triggers.
--
-- PostgreSQL indexes a PK and UNIQUE constraints automatically but NOT foreign
-- keys. We add indexes on the FK columns that drive joins, filtered lookups, and
-- ON DELETE cascades. Composite-PK join tables are already indexed on their
-- leading column, so we only add the reverse-direction index where it's useful.

-- Experiment access paths: "experiments in a project" and walking follow-up chains.
CREATE INDEX idx_experiment_project_id          ON experiment (project_id);
CREATE INDEX idx_experiment_parent_id           ON experiment (parent_experiment_id);

-- Join-table reverse lookups: "projects for a researcher", "experiments for a sample".
CREATE INDEX idx_project_researcher_researcher  ON project_researcher (researcher_id);
CREATE INDEX idx_experiment_sample_sample       ON experiment_sample (sample_id);

-- Measurement access paths. This is the highest-volume table.
CREATE INDEX idx_measurement_experiment_id      ON measurement (experiment_id);
CREATE INDEX idx_measurement_sample_id          ON measurement (sample_id);
CREATE INDEX idx_measurement_type_id            ON measurement (measurement_type_id);
-- Time-ordered reads of an experiment's measurements (results timelines).
CREATE INDEX idx_measurement_experiment_time    ON measurement (experiment_id, measured_at);

-- Attach the shared updated_at trigger to every mutable entity table.
CREATE TRIGGER trg_researcher_updated_at BEFORE UPDATE ON researcher
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_project_updated_at BEFORE UPDATE ON project
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_experiment_updated_at BEFORE UPDATE ON experiment
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_sample_updated_at BEFORE UPDATE ON sample
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();
