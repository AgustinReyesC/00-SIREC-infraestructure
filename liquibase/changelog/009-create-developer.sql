--liquibase formatted sql

--changeset guti:009-create-developer
CREATE TABLE developer (
    uid INTEGER NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
    PRIMARY KEY (uid)
)

--rollback DROP TABLE developer;