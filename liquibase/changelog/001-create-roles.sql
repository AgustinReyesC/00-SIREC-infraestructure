--liquibase formatted sql

--changeset guti:001-create-roles
CREATE TABLE roles (
    id SERIAL PRIMARY KEY,
    name VARCHAR(30) NOT NULL UNIQUE
)

--rollback DROP TABLE roles;

--changeset guti:001-seed-roles
INSERT INTO roles (name) VALUES 
    ('author'), 
    ('reviewer'),
    ('administrator'),
    ('developer');

--rollback DELETE FROM roles WHERE nombre IN ('autor', 'revisor', 'administrador', 'developer');