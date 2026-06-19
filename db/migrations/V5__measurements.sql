-- V5: Measurements. This is the polymorphic part, so most of the design lives here.
--
-- Requirements: measurements come in several shapes (numeric+unit, categorical,
-- free text) and new *kinds* are added as the lab adopts new techniques. We model
-- this as a typed supertype: ONE measurement table with a `value_kind`
-- discriminator and one nullable column per shape, with declarative constraints
-- guaranteeing that exactly the right column is populated. The catalog of
-- techniques (measurement_type) is data, so adopting a new technique is an INSERT,
-- not a migration.
--
-- Why not table-per-kind (class-table inheritance)? More joins, and every new
-- value shape would be a schema change. Why not pure EAV/JSONB? It pushes type
-- safety into application code and makes "average concentration for experiment X"
-- a runtime cast instead of a typed query. See README for the full tradeoff.

-- Catalog of measurement techniques. Each technique has a fixed value shape and,
-- for numeric techniques, a canonical unit (concentration -> mg/L, temperature ->
-- degC). `is_active` lets the lab retire a technique without deleting history.
CREATE TABLE measurement_type (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code        text NOT NULL,
    label       text NOT NULL,
    value_kind  text NOT NULL REFERENCES measurement_value_kind(code),
    unit        text,            -- only meaningful (and only allowed) for numeric
    is_active   boolean NOT NULL DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT measurement_type_code_unique UNIQUE (code),
    -- Unit is a property of numeric techniques only.
    CONSTRAINT measurement_type_unit_only_numeric CHECK (
        (value_kind = 'numeric') OR (unit IS NULL)
    ),
    -- Composite target so a measurement row can prove (via FK) that its
    -- denormalized value_kind matches the kind declared by its type.
    CONSTRAINT measurement_type_id_kind_unique UNIQUE (id, value_kind)
);

-- Allowed options for categorical techniques (e.g. positive/negative, pass/fail).
-- Each option belongs to exactly one type. The constant `value_kind` column plus
-- the composite FK below guarantee options can ONLY attach to categorical types,
-- with no trigger required.
CREATE TABLE measurement_category_option (
    id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    measurement_type_id bigint NOT NULL,
    value_kind          text NOT NULL DEFAULT 'categorical',
    code                text NOT NULL,
    label               text NOT NULL,
    sort_order          int  NOT NULL DEFAULT 0,
    CONSTRAINT mco_kind_is_categorical CHECK (value_kind = 'categorical'),
    CONSTRAINT mco_code_unique_per_type UNIQUE (measurement_type_id, code),
    -- Referenced by measurement's composite FK (must be unique on these columns).
    CONSTRAINT mco_id_unique_per_type UNIQUE (measurement_type_id, id),
    -- The type must exist AND must itself be categorical.
    CONSTRAINT mco_type_must_be_categorical
        FOREIGN KEY (measurement_type_id, value_kind)
        REFERENCES measurement_type (id, value_kind) ON DELETE CASCADE
);

-- The measurements themselves.
CREATE TABLE measurement (
    id                       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    experiment_id            bigint NOT NULL REFERENCES experiment(id) ON DELETE CASCADE,
    -- "usually references the sample" -> nullable on purpose.
    sample_id                bigint REFERENCES sample(id) ON DELETE RESTRICT,
    measurement_type_id      bigint NOT NULL REFERENCES measurement_type(id),
    -- Denormalized from the type, kept in sync by the composite FK below. Carrying
    -- it on the row lets a single CHECK enforce the whole polymorphism.
    value_kind               text NOT NULL,
    -- One column per value shape; exactly one is populated (enforced below).
    value_numeric            numeric,
    value_category_option_id bigint,
    value_text               text,
    measured_at              timestamptz NOT NULL DEFAULT now(),
    notes                    text,
    created_at               timestamptz NOT NULL DEFAULT now(),

    -- (1) value_kind on the row must match the kind declared by its type.
    CONSTRAINT measurement_kind_matches_type
        FOREIGN KEY (measurement_type_id, value_kind)
        REFERENCES measurement_type (id, value_kind),

    -- (2) If categorical, the chosen option must belong to THIS type. The FK is
    --     skipped automatically when value_category_option_id is NULL (numeric/text).
    CONSTRAINT measurement_option_belongs_to_type
        FOREIGN KEY (measurement_type_id, value_category_option_id)
        REFERENCES measurement_category_option (measurement_type_id, id),

    -- (3) Exactly the right value column is populated for the declared kind.
    CONSTRAINT measurement_value_shape CHECK (
        (value_kind = 'numeric'
            AND value_numeric IS NOT NULL
            AND value_category_option_id IS NULL
            AND value_text IS NULL)
        OR (value_kind = 'categorical'
            AND value_category_option_id IS NOT NULL
            AND value_numeric IS NULL
            AND value_text IS NULL)
        OR (value_kind = 'text'
            AND value_text IS NOT NULL
            AND value_numeric IS NULL
            AND value_category_option_id IS NULL)
    )
);
