--liquibase formatted sql

--changeset guti:008-create-administrator
CREATE TABLE administrator(
    uid INTEGER NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
    PRIMARY KEY (uid)
);

--rollback DROP TABLE administrator;