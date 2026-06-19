-- V2: People and the projects they collaborate on.

-- Shared trigger to keep `updated_at` honest at the database layer rather than
-- trusting every writer to set it. This is the only procedural code in the schema;
-- everything else is declarative. Defined once, attached per-table in V6.
CREATE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Researchers: the scientists who conduct experiments.
-- Surrogate bigint PK (see README for the UUID-vs-bigint tradeoff). Email is the
-- natural business key and is enforced unique.
CREATE TABLE researcher (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   text NOT NULL,
    email       text NOT NULL,
    phone       text,
    role_code   text NOT NULL REFERENCES researcher_role(code),
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT researcher_email_unique UNIQUE (email),
    CONSTRAINT researcher_full_name_not_blank CHECK (length(btrim(full_name)) > 0)
);

-- Projects: research initiatives that group related experiments.
CREATE TABLE project (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title       text NOT NULL,
    description text,
    status_code text NOT NULL REFERENCES project_status(code),
    created_at  timestamptz NOT NULL DEFAULT now(),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT project_title_not_blank CHECK (length(btrim(title)) > 0)
);

-- Many-to-many: researchers collaborate on multiple projects and projects have
-- multiple researchers. The join row carries `joined_at`; per-project role is
-- intentionally left out for now (see README open questions).
CREATE TABLE project_researcher (
    project_id    bigint NOT NULL REFERENCES project(id) ON DELETE CASCADE,
    researcher_id bigint NOT NULL REFERENCES researcher(id) ON DELETE RESTRICT,
    joined_at     timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (project_id, researcher_id)
);
