--liquibase formatted sql

--changeset guti:011-project-open-title-index
-- HU-01 / CA-07: an author cannot have two OPEN projects with the same title
-- (case-insensitive). Other authors may reuse the title. The backend checks
-- this first (ProjectsService.assertTitleIsAvailable); this index guarantees
-- it even when two requests arrive at the same time.
CREATE UNIQUE INDEX ux_project_open_title_by_author
    ON project (author_id, lower(project_name))
    WHERE project_status = 'open';
--rollback DROP INDEX ux_project_open_title_by_author;
