--liquibase formatted sql

--changeset guti:005-create-knowledge-areas
CREATE TABLE knowledge_areas(
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE
);

--rollback DROP TABLE knowledge_areas;