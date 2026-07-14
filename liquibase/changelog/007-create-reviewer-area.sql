--liquibase formatted sql

--changeset guti:007-create-reviewer-area
CREATE TABLE reviewer_area (
    uid INTEGER NOT NULL REFERENCES reviewer(uid) ON DELETE CASCADE,
    knowledge_id INTEGER NOT NULL REFERENCES knowledge_areas(id) ON DELETE RESTRICT,
    PRIMARY KEY (uid, knowledge_id)
);

-- rollback DROP TABLE reviewer_area;

--changeset guti:007-index-reviewer-areas-area
CREATE INDEX idx_reviewer_areas_area_id ON reviewer_area(knowledge_id);

--rollback DROP INDEX idx_reviewer_areas_area_id;
