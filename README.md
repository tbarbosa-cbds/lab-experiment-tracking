# Laboratory Experiment Tracking: Data Model

A Postgres data model for a research lab: projects, the experiments under them, the
samples those experiments consume, and the measurements they produce. The schema is
delivered as ordered SQL migrations (run by [Flyway](https://flywaydb.org/)) plus
seed data that covers the scenarios in the brief. It all comes up in Docker.

## Quick start

You'll need Docker with the Compose plugin. From the repo root:

```bash
docker compose up
```

That one command starts Postgres 16, waits for it to report healthy, then runs
Flyway, which applies the schema (`db/migrations`) and then the seed (`db/seed`).
Flyway is a one-shot job, so its container exits when it finishes. The database
stays up.

Connect with whatever client you like:

```bash
psql postgresql://lab:lab@localhost:5433/lab_tracking
# or:  docker exec -it lab_tracking_db psql -U lab -d lab_tracking
```

The host port is 5433 (mapped to 5432 inside the container) so it won't collide
with a Postgres you might already be running locally. Change it in
`docker-compose.yml` if you'd rather.

Reset and reapply from scratch:

```bash
docker compose down -v && docker compose up
```

Want the schema without the demo data? Drop the `filesystem:/flyway/sql/seed` entry
from the `-locations` line in `docker-compose.yml`. The controlled-vocabulary
reference data still loads, because that lives in the migrations, not the seed.

## Data model

```mermaid
erDiagram
    researcher_role ||--o{ researcher : "classifies"
    project_status  ||--o{ project : "classifies"
    experiment_status ||--o{ experiment : "classifies"
    sample_type     ||--o{ sample : "classifies"

    researcher ||--o{ project_researcher : ""
    project    ||--o{ project_researcher : ""

    project    ||--o{ experiment : "groups"
    experiment ||--o{ experiment : "follow-up of"

    experiment ||--o{ experiment_sample : ""
    sample     ||--o{ experiment_sample : ""

    experiment ||--o{ measurement : "produces"
    sample     o|--o{ measurement : "taken from"

    measurement_value_kind ||--o{ measurement_type : "shape of"
    measurement_type ||--o{ measurement_category_option : "allowed values"
    measurement_type ||--o{ measurement : "classifies"
    measurement_category_option |o--o{ measurement : "selected value"

    researcher {
        bigint id PK
        text   full_name
        text   email UK
        text   role_code FK
    }
    project {
        bigint id PK
        text   title
        text   status_code FK
    }
    experiment {
        bigint id PK
        bigint project_id FK
        bigint parent_experiment_id FK
        text   title
        text   hypothesis
        text   status_code FK
        date   start_date
        date   end_date
    }
    sample {
        bigint id PK
        text   sample_code UK
        text   sample_type_code FK
        timestamptz collected_at
        text   storage_location
    }
    measurement_type {
        bigint id PK
        text   code UK
        text   value_kind FK
        text   unit
        boolean is_active
    }
    measurement_category_option {
        bigint id PK
        bigint measurement_type_id FK
        text   code
        text   label
    }
    measurement {
        bigint id PK
        bigint experiment_id FK
        bigint sample_id FK
        bigint measurement_type_id FK
        text   value_kind
        numeric value_numeric
        bigint value_category_option_id FK
        text   value_text
        timestamptz measured_at
    }
```

The five entities from the brief (researchers, projects, experiments, samples,
measurements), the join tables between them, and a handful of small reference
tables for the controlled vocabularies: roles, lifecycle statuses, sample types.

### Measurements: the decision that mattered

Most of the design effort went here. Measurements are polymorphic: numeric readings
with a unit, categorical outcomes, free-text observations, and the lab keeps adding
new kinds as it adopts new techniques.

I modelled it as a typed supertype. One `measurement` table, a `value_kind`
discriminator (`numeric` / `categorical` / `text`), and one nullable column per
shape (`value_numeric`, `value_category_option_id`, `value_text`). A `CHECK` makes
sure exactly the right column is populated for the declared kind. The catalog of
techniques sits in `measurement_type`, which is data rather than schema, so adopting
something new like "viral load, copies/mL" is an `INSERT`, not a migration.

The integrity is all declarative, no triggers:

- A composite FK `(measurement_type_id, value_kind)` against
  `measurement_type(id, value_kind)` ties each row's `value_kind` to the kind its
  technique actually declares, so the discriminator can't drift out of sync.
- For categorical readings, a second composite FK checks that the chosen option
  really belongs to that technique. It gets skipped automatically on numeric/text
  rows, where the option column is `NULL` (Postgres doesn't enforce a composite FK
  when part of it is null, which is exactly the behaviour I want here).
- Options can only attach to categorical techniques in the first place, enforced by
  a constant `value_kind = 'categorical'` column and the same composite-FK trick.

The upshot is that you can't store a temperature in the text column, attach a
pass/fail option to a numeric technique, or record a categorical value outside the
technique's allowed list, and none of it depends on application code to stay true.
This is also the part I'd most want to walk a reviewer through, since the
composite-FK-with-a-null-component does a lot of quiet work.

### Convenience views

`V7__analytics_views.sql` adds a few read-side views, mostly to show the polymorphic
table stays pleasant to query:

- `measurement_detail`: flattens each measurement into one rendered `display_value`
  plus the typed columns.
- `experiment_summary`: per-experiment sample and measurement counts, with status.
- `project_overview`: per-project researcher and experiment counts.
- `experiment_lineage`: a recursive walk of the follow-up chain (root + depth).

```sql
-- All measurements for a project, human-readable:
SELECT * FROM measurement_detail WHERE experiment_id IN (
  SELECT id FROM experiment WHERE project_id = 1
) ORDER BY measured_at;

-- Follow-up depth of every experiment:
SELECT * FROM experiment_lineage ORDER BY root_experiment_id, depth;
```

## Assumptions

The brief leaves gaps on purpose. Where I committed, and why:

1. Controlled vocabularies (roles, statuses, sample types) are reference tables, not
   native `ENUM`s. They're easy to amend without an `ALTER TYPE`, they join cleanly
   for reporting, and they can carry metadata like labels, ordering, and a
   terminal-state flag. The one exception is `measurement_value_kind`, the three
   value shapes, which is closed and structural.
2. A unit belongs to a technique, not to an individual reading. "Concentration" is
   always mg/L here, "temperature" always °C. If a technique genuinely needs
   per-reading units, that's a small change (see open questions).
3. An experiment has at most one direct predecessor, modelled as a self-referencing
   FK. That gives a replication/iteration chain. Multiple predecessors would mean a
   join table instead.
4. The sample on a measurement is optional, because the brief says measurements
   "usually" reference one. The seed includes an instrument-level QC check with no
   sample, to make the point.
5. PKs are surrogate `bigint` identities, with the natural keys (`email`,
   `sample_code`, technique `code`) kept `UNIQUE` alongside, so re-coding a business
   key never ripples through the FKs.
6. Lifecycle status is stored but not enforced as a state machine. Any status can be
   set; which transitions are legal is treated as application logic for now.
7. No soft-delete or history. Deletes lean on explicit `ON DELETE` rules: `RESTRICT`
   where provenance matters, `CASCADE` for genuinely owned children.
8. `measured_at` is a single timestamp. Measurements are point-in-time; no ranges or
   per-measurement instrument time series.

## Key tradeoffs

**Typed supertype vs. the alternatives.** I went back and forth on this one.
Table-per-kind (class-table inheritance) is arguably cleaner on paper, but it
multiplies joins and turns every new value shape into a schema change. A pure EAV or
JSONB blob is the most flexible, but it shoves type validation into application code
and turns "average concentration for experiment X" into a runtime cast. The typed
supertype keeps everything in one table that's easy to query and index while still
getting real type safety from `CHECK` and the composite FKs. The bet is that the
*set of value shapes* stays small and stable even as the *catalog of techniques*
keeps growing, which is how the lab described their work.

**Reference tables over `ENUM`s.** Operational flexibility, paid for with a join and
an FK per lookup. Cheap at this scale.

**The denormalized `value_kind` on `measurement`** is deliberate duplication. It
buys a single `CHECK` that enforces the whole polymorphism, and the composite FK
keeps the copy honest, so I think it pays for itself.

**Seeding through Flyway** is a convenience for the challenge, not something I'd
ship. That's why it sits in its own location you can drop.

### One thing I deliberately left out

I didn't build a generic audit/history layer (temporal tables, `*_history` shadow
tables, valid-time/transaction-time columns). In a regulated lab it's genuinely
valuable, since reproducibility and provenance are real concerns, but it's a big
cross-cutting design with real costs: write amplification, query complexity, a
retention policy. The brief asks for a data model of the described entities, not an
audit system, so I'd rather raise it as a question for the lab than quietly
over-build. The door stays open either way: `measurement` rows are effectively
append-only already, and the mutable entities carry `created_at`/`updated_at`.

## Open questions for the lab

1. **Corrections and provenance.** When a reading is wrong, do you fix it in place
   or append a correction and keep the original? That answer decides whether we need
   an audit layer and whether `measurement` should be strictly append-only.
2. **Lifecycle rules.** Are some status transitions forbidden (can a completed
   project reopen)? If so, should the database refuse them, or is that the app's job?
3. **Per-project roles.** Does someone's role change by project, lead on one and
   contributor on another? If so, role moves onto `project_researcher`.
4. **Sample usage detail.** Do you need to capture how a sample was used, quantity
   consumed, control vs. treatment? Right now the link is a bare association.
5. **Units and instruments.** Can one technique be recorded in more than one unit,
   and do you want the instrument or operator behind a reading tracked?
6. **Multiple predecessors.** Can an experiment follow up on more than one earlier
   experiment? That turns the self-FK into a join table.
7. **Deletion and retention.** Do samples and experiments ever truly get deleted, or
   only retired? Changes the `ON DELETE` rules and might add an `archived_at`.
8. **One lab or many?** If this is multi-tenant, the data needs ownership and
   isolation (likely row-level security).

## Layout

```
docker-compose.yml          # single-command startup (db + Flyway)
db/
  migrations/               # schema, applied in version order
    V1__reference_tables.sql
    V2__researchers_projects.sql
    V3__experiments.sql
    V4__samples.sql
    V5__measurements.sql
    V6__indexes_and_triggers.sql
    V7__analytics_views.sql
    V8__reference_data.sql
  seed/
    V900__seed_data.sql      # technique catalog + demo scenario
```
