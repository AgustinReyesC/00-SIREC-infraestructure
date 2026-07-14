--liquibase formatted sql

--changeset guti:006-create-reviewer
CREATE TABLE reviewer (
    uid INTEGER NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
    CURP VARCHAR(30),
    review_count INTEGER NOT NULL DEFAULT 0,
    max_reviews INTEGER NOT NULL DEFAULT 5,
    PRIMARY KEY (uid)
);

--rollback DROP TABLE reviewer;