--liquibase formatted sql

--changeset guti:004-create-author
CREATE TABLE author (
    uid INTEGER NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
    name VARCHAR(30) NOT NULL,
    last_name VARCHAR(30) NOT NULL,
    second_last_name VARCHAR(30),
    ORCID VARCHAR(50),
    institution VARCHAR(50) NOT NULL,
    address_street VARCHAR(50),
    address_number VARCHAR(10),
    address_col VARCHAR(50),
    address_city VARCHAR(50),
    address_state VARCHAR(30),
    address_country VARCHAR(30),
    PRIMARY KEY (uid)
);

--rollback DROP TABLE author;