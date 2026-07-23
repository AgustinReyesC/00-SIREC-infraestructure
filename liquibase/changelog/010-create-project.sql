--liquibase formatted sql

--changeset guti:001-enum-types splitStatements:true endDelimiter:;
CREATE TYPE project_status AS ENUM ('open', 'closed_approved', 'closed_rejected');
CREATE TYPE version_decision AS ENUM ('pending', 'approved', 'rejected', 'changes');
CREATE TYPE eval_decision AS ENUM ('pending', 'approved', 'rejected', 'changes');
--rollback DROP TYPE eval_decision; DROP TYPE version_decision; DROP TYPE project_status;


--changeset guti:002-project-table
CREATE TABLE project (
    id                  BIGSERIAL PRIMARY KEY,
    project_name        TEXT NOT NULL,
    project_description TEXT,
    author_id           BIGINT REFERENCES author(uid),
    project_status      project_status NOT NULL DEFAULT 'open',
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
--rollback DROP TABLE project;



--changeset guti:003-document-table
-- v1 and v2 of the project. The APP creates v2 after v1 ends in 'changes'.
CREATE TABLE document (
    id             BIGSERIAL PRIMARY KEY,
    project_id     BIGINT NOT NULL REFERENCES project(id) ON DELETE CASCADE,
    version_number SMALLINT NOT NULL CHECK (version_number IN (1, 2)),
    file_name      TEXT,
    file_url       TEXT,
    result         version_decision NOT NULL DEFAULT 'pending',
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT ux_document_project_version UNIQUE (project_id, version_number)
);
--rollback DROP TABLE document;


--changeset guti:004-review-slot-table
-- One of the 3 reviewer seats of a project. The rubric format itself is
-- fixed in the app (all reviewers fill the same one), so the slot has
-- no content of its own — it just anchors assignments and evaluations.
CREATE TABLE review_slot (
    id          BIGSERIAL PRIMARY KEY,
    project_id  BIGINT NOT NULL REFERENCES project(id) ON DELETE CASCADE,
    slot_number SMALLINT NOT NULL CHECK (slot_number IN (1, 2, 3)),
    CONSTRAINT ux_slot_project_number UNIQUE (project_id, slot_number)
);
--rollback DROP TABLE review_slot;

--changeset guti:005-slot-assignment-table
-- Which reviewer occupies each seat. History is kept: to replace a
-- reviewer, set removed_at and insert the new assignment.
CREATE TABLE slot_assignment (
    id          BIGSERIAL PRIMARY KEY,
    slot_id     BIGINT NOT NULL REFERENCES review_slot(id) ON DELETE CASCADE,
    reviewer_id BIGINT NOT NULL REFERENCES reviewer(uid),
    late        BOOLEAN NOT NULL DEFAULT FALSE,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    removed_at  TIMESTAMPTZ
);

CREATE UNIQUE INDEX ux_active_assignment_by_slot
    ON slot_assignment (slot_id)
    WHERE removed_at IS NULL;
--rollback DROP TABLE slot_assignment;

--changeset guti:006-late-check-trigger splitStatements:false
-- If v2 already exists when assigning, the reviewer comes in "late".
CREATE OR REPLACE FUNCTION fn_late_check()
RETURNS TRIGGER AS $$
DECLARE
    v_project_id BIGINT;
BEGIN
    SELECT project_id INTO v_project_id FROM review_slot WHERE id = NEW.slot_id;

    NEW.late := EXISTS (
        SELECT 1 FROM document
        WHERE project_id = v_project_id AND version_number = 2
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_late_check
    BEFORE INSERT ON slot_assignment
    FOR EACH ROW EXECUTE FUNCTION fn_late_check();
--rollback DROP TRIGGER trg_late_check ON slot_assignment; DROP FUNCTION fn_late_check();

--changeset guti:007-evaluation-table
-- The filled rubric of one seat for one document version.
-- (slot, document v1) = first review; (slot, document v2) = second review.
-- system_note stores automatic messages set by the consensus trigger.
CREATE TABLE evaluation (
    id          BIGSERIAL PRIMARY KEY,
    slot_id     BIGINT NOT NULL REFERENCES review_slot(id) ON DELETE CASCADE,
    document_id BIGINT NOT NULL REFERENCES document(id) ON DELETE CASCADE,
    reviewer_id BIGINT REFERENCES reviewer(uid),
    decision    eval_decision NOT NULL DEFAULT 'pending',
    score       NUMERIC(5,2),
    comment     TEXT,
    system_note TEXT,
    decided_at  TIMESTAMPTZ,
    CONSTRAINT ux_evaluation_slot_version UNIQUE (slot_id, document_id)
);
--rollback DROP TABLE evaluation;

--changeset guti:008-consensus-trigger splitStatements:false
-- Rules when a decision is saved:
--   2+ approved -> close project/document; pendings get system_note
--   2+ rejected -> same, with rejected
--   2+ changes (v1 only) -> document v1 marked 'changes';
--        pending v1 evaluations get system_note.
--        The APP creates document v2 (it needs the new file);
--        on insert of v2, trigger 009 generates the v2 evaluations.
CREATE OR REPLACE FUNCTION fn_assess_consensus()
RETURNS TRIGGER AS $$
DECLARE
    v_doc      document%ROWTYPE;
    v_approved INT;
    v_rejected INT;
    v_changes  INT;
BEGIN
    SELECT * INTO v_doc FROM document WHERE id = NEW.document_id;

    SELECT
        COUNT(*) FILTER (WHERE decision = 'approved'),
        COUNT(*) FILTER (WHERE decision = 'rejected'),
        COUNT(*) FILTER (WHERE decision = 'changes')
    INTO v_approved, v_rejected, v_changes
    FROM evaluation
    WHERE document_id = NEW.document_id;

    IF v_approved >= 2 THEN
        UPDATE document SET result = 'approved' WHERE id = v_doc.id;
        UPDATE project  SET project_status = 'closed_approved' WHERE id = v_doc.project_id;
        UPDATE evaluation
           SET system_note = 'Los demás revisores han aprobado el proyecto'
         WHERE document_id = v_doc.id AND decision = 'pending';

    ELSIF v_rejected >= 2 THEN
        UPDATE document SET result = 'rejected' WHERE id = v_doc.id;
        UPDATE project  SET project_status = 'closed_rejected' WHERE id = v_doc.project_id;
        UPDATE evaluation
           SET system_note = 'Los demás revisores han rechazado el proyecto'
         WHERE document_id = v_doc.id AND decision = 'pending';

    ELSIF v_changes >= 2 AND v_doc.version_number = 1 THEN
        UPDATE document SET result = 'changes' WHERE id = v_doc.id;
        UPDATE evaluation
           SET system_note = 'Los demás revisores han aceptado cambios'
         WHERE document_id = v_doc.id AND decision = 'pending';
        -- the app detects document.result = 'changes' and creates v2
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_assess_consensus
    AFTER INSERT OR UPDATE OF decision ON evaluation
    FOR EACH ROW
    WHEN (NEW.decision <> 'pending')
    EXECUTE FUNCTION fn_assess_consensus();
--rollback DROP TRIGGER trg_assess_consensus ON evaluation; DROP FUNCTION fn_assess_consensus();

--changeset guti:009-v2-evaluations-trigger splitStatements:false
-- When document v2 is created, the 3 pending evaluations are generated
-- (one per seat) preloading each seat's active reviewer.
CREATE OR REPLACE FUNCTION fn_create_v2_evaluations()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.version_number = 2 THEN
        INSERT INTO evaluation (slot_id, document_id, reviewer_id)
        SELECT s.id, NEW.id, sa.reviewer_id
        FROM review_slot s
        LEFT JOIN slot_assignment sa
               ON sa.slot_id = s.id AND sa.removed_at IS NULL
        WHERE s.project_id = NEW.project_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_create_v2_evaluations
    AFTER INSERT ON document
    FOR EACH ROW EXECUTE FUNCTION fn_create_v2_evaluations();
--rollback DROP TRIGGER trg_create_v2_evaluations ON document; DROP FUNCTION fn_create_v2_evaluations();

--changeset guti:010-visibility-view splitStatements:false
-- Which evaluations each ACTIVE reviewer can see:
--   - always their own
--   - someone else's v1 only if it ended in 'changes'
--     (so a replacement gets context for v2 without reading
--      other v1 evaluations)
CREATE OR REPLACE VIEW v_visible_evaluations AS
SELECT sa.reviewer_id AS current_reviewer,
       e.id AS evaluation_id,
       e.slot_id,
       e.document_id,
       d.version_number,
       e.decision,
       e.score,
       e.comment,
       e.system_note
FROM slot_assignment sa
JOIN evaluation e ON e.slot_id = sa.slot_id
JOIN document d   ON d.id = e.document_id
WHERE sa.removed_at IS NULL
  AND (
        e.reviewer_id = sa.reviewer_id           -- own evaluation
     OR e.reviewer_id IS NULL                    -- no owner yet
     OR (d.version_number = 1 AND e.decision = 'changes')
  );
--rollback DROP VIEW v_visible_evaluations;

--changeset guti:011-v2-notifications-view splitStatements:false
-- Who to notify once v2 exists: active reviewers that did NOT issue
-- a firm decision on v1 (pending / changes / no evaluation) plus lates.
-- Reviewers who already approved/rejected on v1 are never notified again.
CREATE OR REPLACE VIEW v_reviewers_to_notify_v2 AS
SELECT DISTINCT sa.reviewer_id, s.project_id, s.id AS slot_id, sa.late
FROM slot_assignment sa
JOIN review_slot s ON s.id = sa.slot_id
JOIN document d2 ON d2.project_id = s.project_id AND d2.version_number = 2
WHERE sa.removed_at IS NULL
  AND (
       sa.late = TRUE
    OR EXISTS (
        SELECT 1 FROM evaluation e
        JOIN document d1 ON d1.id = e.document_id
        WHERE e.slot_id = s.id
          AND d1.version_number = 1
          AND e.reviewer_id = sa.reviewer_id
          AND e.decision IN ('pending', 'changes')
    )
    OR NOT EXISTS (
        SELECT 1 FROM evaluation e
        JOIN document d1 ON d1.id = e.document_id
        WHERE e.slot_id = s.id
          AND d1.version_number = 1
          AND e.reviewer_id = sa.reviewer_id
    )
  );
--rollback DROP VIEW v_reviewers_to_notify_v2;