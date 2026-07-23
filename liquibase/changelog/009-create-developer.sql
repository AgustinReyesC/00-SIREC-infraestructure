--liquibase formatted sql

--changeset guti:009-create-developer
CREATE TABLE developer (
    uid INTEGER NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
    is_owner BOOLEAN NOT NULL DEFAULT false,
    PRIMARY KEY (uid)
)

--rollback DROP TABLE developer;