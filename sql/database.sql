/* =====================================================================
   BIIT Director's Dashboard for Paper Setting - complete database script
   Target : Microsoft SQL Server 2022 or later (tested on SQL Server 2025 LocalDB).
   Run    : open this file in SSMS and press Execute (F5) as a normal query.
            SQLCMD mode is NOT needed. Use a login that can create databases.

   WARNING: this script runs DROP DATABASE IF EXISTS on [BIIT_FYP_PaperSetting] and
   then creates it again. Every table, row and file reference in an existing
   database with that name is deleted. Back it up first if it holds data.

   Creates database [BIIT_FYP_PaperSetting] with all tables, keys, constraints,
   indexes, views, functions, procedures, the trigger, executor roles and
   permissions, including every change up to the per-question assignment feature
   (QUESTION_ASSIGNMENT) and the session datesheet (first exam date + deadline).

   Data: every table is empty except
     - ROLE            4 fixed roles
     - SYSTEM_SETTINGS 1 row (no current exam until a datesheet is confirmed)
     - APP_USER        2 accounts: Director and Data Cell
     - USER_ROLE       1 open role for each of the 2 accounts
   Passwords are stored as ASP.NET Core PasswordHasher hashes, the same format
   the API (PasswordVerifier) checks and writes. No plain-text password is stored.

   Safety
   - Everything after CREATE DATABASE runs in ONE transaction. A guard after
     every batch stops at the first error: the transaction is rolled back,
     the remaining batches are only compiled (SET NOEXEC ON), and the empty
     database created by this run is dropped. A failed run leaves nothing.
   - Success is reported only after the final check verifies every object,
     dependency, index, permission and seed row.
   To install under another name, replace every BIIT_FYP_PaperSetting in this file
   (the per-section checks also accept names starting with BIITTest).
   ===================================================================== */
SET NOEXEC OFF;   -- clear any state left in this SSMS window by an earlier run
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
SET QUOTED_IDENTIFIER ON;   -- required by the filtered unique indexes
SET XACT_ABORT ON;          -- any runtime error rolls the whole installation back
GO
USE [master];
GO
EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=NULL;
EXEC sys.sp_set_session_context @key=N'biit_install_created',@value=NULL;
EXEC sys.sp_set_session_context @key=N'biit_install_ok',@value=NULL;
-- Recreate from scratch: an existing database with this name is dropped first.
IF DB_ID(N'BIIT_FYP_PaperSetting') IS NOT NULL
    ALTER DATABASE [BIIT_FYP_PaperSetting] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
DROP DATABASE IF EXISTS [BIIT_FYP_PaperSetting];
CREATE DATABASE [BIIT_FYP_PaperSetting] COLLATE SQL_Latin1_General_CP1_CI_AS;
EXEC sys.sp_set_session_context @key=N'biit_install_created',@value=1;
GO
USE [BIIT_FYP_PaperSetting];
GO
-- Stop here unless this run created the database (it existed, or CREATE DATABASE failed).
-- Later batches are then only compiled, never executed.
IF SESSION_CONTEXT(N'biit_install_created') IS NULL
BEGIN
    EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1;
    SET NOEXEC ON;
END;
GO
IF DB_NAME()<>N'BIIT_FYP_PaperSetting'
BEGIN
    EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1;
    RAISERROR(N'Could not switch to [BIIT_FYP_PaperSetting]. Nothing was installed.',16,1);
    SET NOEXEC ON;
END;
GO
BEGIN TRANSACTION;   -- committed only after the final verification
GO

/* =====================================================================
   Source: base/01_Tables.sql
   ===================================================================== */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/01_Tables.sql',1); SET NOEXEC ON; END;
GO
CREATE TABLE [dbo].[DEPARTMENT] (
    [department_id] int IDENTITY(1,1) NOT NULL,
    [department_code] nvarchar(40) NOT NULL,
    [department_name] nvarchar(200) NOT NULL,
    CONSTRAINT [PK_DEPARTMENT] PRIMARY KEY ([department_id]),
    CONSTRAINT [UQ_DEPARTMENT_1] UNIQUE ([department_code])
);

CREATE TABLE [dbo].[APP_USER] (
    [user_id] int IDENTITY(1,1) NOT NULL,
    [staff_number] nvarchar(200) NOT NULL,
    [full_name] nvarchar(200) NOT NULL,
    [email] nvarchar(256) NOT NULL,
    [password_hash] nvarchar(256) NOT NULL,
    [home_department_id] int NULL,
    [phone_number] nvarchar(30) NULL,
    [designation] nvarchar(100) NULL,
    [profile_photo_file_asset_id] int NULL,
    [is_active] bit NOT NULL CONSTRAINT [DF_APP_USER_is_active] DEFAULT (1),
    CONSTRAINT [PK_APP_USER] PRIMARY KEY ([user_id]),
    CONSTRAINT [UQ_APP_USER_1] UNIQUE ([staff_number]),
    CONSTRAINT [UQ_APP_USER_2] UNIQUE ([email])
);

CREATE TABLE [dbo].[ROLE] (
    [role_id] int IDENTITY(1,1) NOT NULL,
    [role_code] nvarchar(40) NOT NULL,
    CONSTRAINT [PK_ROLE] PRIMARY KEY ([role_id]),
    CONSTRAINT [UQ_ROLE_1] UNIQUE ([role_code]),
    CONSTRAINT [CK_ROLE_1] CHECK ([role_code] IN (N'TEACHER',N'HOD',N'DIRECTOR',N'DATA_CELL'))
);

CREATE TABLE [dbo].[USER_ROLE] (
    [user_role_id] int IDENTITY(1,1) NOT NULL,
    [user_id] int NOT NULL,
    [role_id] int NOT NULL,
    [department_id] int NULL,
    [valid_from] datetime2(0) NOT NULL,
    [valid_until] datetime2(0) NULL,
    CONSTRAINT [PK_USER_ROLE] PRIMARY KEY ([user_role_id]),
    CONSTRAINT [UQ_USER_ROLE_1] UNIQUE ([user_id], [role_id], [department_id], [valid_from]),
    CONSTRAINT [CK_USER_ROLE_1] CHECK ([valid_until] IS NULL OR [valid_until] > [valid_from])
);

CREATE TABLE [dbo].[DIRECTOR_DELEGATION] (
    [delegation_id] int IDENTITY(1,1) NOT NULL,
    [grantor_user_role_id] int NOT NULL,
    [delegate_user_id] int NOT NULL,
    [starts_at] datetime2(0) NOT NULL,
    [ends_at] datetime2(0) NOT NULL,
    [revoked_at] datetime2(0) NULL,
    [revoked_by_user_id] int NULL,
    [reason] nvarchar(500) NULL,
    CONSTRAINT [PK_DIRECTOR_DELEGATION] PRIMARY KEY ([delegation_id]),
    CONSTRAINT [CK_DIRECTOR_DELEGATION_1] CHECK ([ends_at] > [starts_at]),
    CONSTRAINT [CK_DIRECTOR_DELEGATION_2] CHECK (([revoked_at] IS NULL AND [revoked_by_user_id] IS NULL) OR ([revoked_at] IS NOT NULL AND [revoked_by_user_id] IS NOT NULL))
);

CREATE TABLE [dbo].[ACADEMIC_SESSION] (
    [session_id] int IDENTITY(1,1) NOT NULL,
    [session_name] nvarchar(200) NOT NULL,
    [starts_on] date NOT NULL,
    [ends_on] date NOT NULL,
    CONSTRAINT [PK_ACADEMIC_SESSION] PRIMARY KEY ([session_id]),
    CONSTRAINT [UQ_ACADEMIC_SESSION_1] UNIQUE ([session_name]),
    CONSTRAINT [CK_ACADEMIC_SESSION_1] CHECK ([ends_on] > [starts_on])
);

CREATE TABLE [dbo].[PROGRAM] (
    [program_id] int IDENTITY(1,1) NOT NULL,
    [department_id] int NOT NULL,
    [program_code] nvarchar(40) NOT NULL,
    [program_name] nvarchar(200) NOT NULL,
    CONSTRAINT [PK_PROGRAM] PRIMARY KEY ([program_id]),
    CONSTRAINT [UQ_PROGRAM_1] UNIQUE ([program_code])
);

CREATE TABLE [dbo].[SECTION] (
    [section_id] int IDENTITY(1,1) NOT NULL,
    [program_id] int NOT NULL,
    [session_id] int NOT NULL,
    [section_name] nvarchar(200) NOT NULL,
    [semester_number] int NOT NULL,
    CONSTRAINT [PK_SECTION] PRIMARY KEY ([section_id]),
    CONSTRAINT [UQ_SECTION_1] UNIQUE ([program_id], [session_id], [semester_number], [section_name]),
    CONSTRAINT [CK_SECTION_1] CHECK ([semester_number] BETWEEN 1 AND 12)
);

CREATE TABLE [dbo].[COURSE] (
    [course_id] int IDENTITY(1,1) NOT NULL,
    [owner_department_id] int NOT NULL,
    [course_code] nvarchar(40) NOT NULL,
    [course_title] nvarchar(200) NOT NULL,
    CONSTRAINT [PK_COURSE] PRIMARY KEY ([course_id]),
    CONSTRAINT [UQ_COURSE_1] UNIQUE ([course_code])
);

CREATE TABLE [dbo].[COURSE_OUTLINE] (
    [outline_id] int IDENTITY(1,1) NOT NULL,
    [course_id] int NOT NULL,
    [version_number] int NOT NULL,
    [published_at] datetime2(0) NULL,
    CONSTRAINT [PK_COURSE_OUTLINE] PRIMARY KEY ([outline_id]),
    CONSTRAINT [UQ_COURSE_OUTLINE_1] UNIQUE ([course_id], [version_number]),
    CONSTRAINT [CK_COURSE_OUTLINE_1] CHECK ([version_number] > 0)
);

CREATE TABLE [dbo].[COURSE_OFFERING] (
    [offering_id] int IDENTITY(1,1) NOT NULL,
    [course_id] int NOT NULL,
    [outline_id] int NOT NULL,
    [session_id] int NOT NULL,
    [lead_department_id] int NOT NULL,
    CONSTRAINT [PK_COURSE_OFFERING] PRIMARY KEY ([offering_id]),
    CONSTRAINT [UQ_COURSE_OFFERING_1] UNIQUE ([course_id], [session_id])
);

CREATE TABLE [dbo].[OFFERING_SECTION] (
    [offering_section_id] int IDENTITY(1,1) NOT NULL,
    [offering_id] int NOT NULL,
    [section_id] int NOT NULL,
    CONSTRAINT [PK_OFFERING_SECTION] PRIMARY KEY ([offering_section_id]),
    CONSTRAINT [UQ_OFFERING_SECTION_1] UNIQUE ([offering_id], [section_id])
);

CREATE TABLE [dbo].[TEACHING_ASSIGNMENT] (
    [teaching_assignment_id] int IDENTITY(1,1) NOT NULL,
    [offering_section_id] int NOT NULL,
    [teacher_user_id] int NOT NULL,
    [starts_at] datetime2(0) NOT NULL,
    [ends_at] datetime2(0) NULL,
    CONSTRAINT [PK_TEACHING_ASSIGNMENT] PRIMARY KEY ([teaching_assignment_id]),
    CONSTRAINT [CK_TEACHING_ASSIGNMENT_1] CHECK ([ends_at] IS NULL OR [ends_at] > [starts_at])
);

CREATE TABLE [dbo].[TOPIC] (
    [topic_id] int IDENTITY(1,1) NOT NULL,
    [outline_id] int NOT NULL,
    [topic_title] nvarchar(200) NOT NULL,
    [week_number] int NULL,
    [parent_topic_id] int NULL,
    [sort_order] int NOT NULL CONSTRAINT [DF_TOPIC_sort_order] DEFAULT (1),
    CONSTRAINT [UQ_TOPIC_Outline] UNIQUE ([topic_id], [outline_id]),
    CONSTRAINT [CK_TOPIC_Parent] CHECK ([parent_topic_id] IS NULL OR [parent_topic_id] <> [topic_id]),
    CONSTRAINT [CK_TOPIC_Order] CHECK ([sort_order] > 0),
    CONSTRAINT [CK_TOPIC_Week] CHECK ([week_number] IS NULL OR [week_number] > 0),
    CONSTRAINT [PK_TOPIC] PRIMARY KEY ([topic_id]),
    CONSTRAINT [UQ_TOPIC_1] UNIQUE ([outline_id], [parent_topic_id], [topic_title])
);

CREATE TABLE [dbo].[CLO] (
    [clo_id] int IDENTITY(1,1) NOT NULL,
    [outline_id] int NOT NULL,
    [clo_code] nvarchar(40) NOT NULL,
    [clo_statement] nvarchar(max) NOT NULL,
    CONSTRAINT [PK_CLO] PRIMARY KEY ([clo_id]),
    CONSTRAINT [UQ_CLO_1] UNIQUE ([outline_id], [clo_code])
);

CREATE TABLE [dbo].[TOPIC_CLO] (
    [topic_id] int NOT NULL,
    [clo_id] int NOT NULL,
    CONSTRAINT [PK_TOPIC_CLO] PRIMARY KEY ([topic_id], [clo_id])
);

CREATE TABLE [dbo].[EXAM_CYCLE] (
    [exam_cycle_id] int IDENTITY(1,1) NOT NULL,
    [session_id] int NOT NULL,
    [exam_type] nvarchar(40) NOT NULL,
    CONSTRAINT [PK_EXAM_CYCLE] PRIMARY KEY ([exam_cycle_id]),
    CONSTRAINT [UQ_EXAM_CYCLE_1] UNIQUE ([session_id], [exam_type])
);

CREATE TABLE [dbo].[COURSE_EXAM] (
    [course_exam_id] int IDENTITY(1,1) NOT NULL,
    [offering_id] int NOT NULL,
    [exam_cycle_id] int NOT NULL,
    [required_marks] decimal(10,2) NOT NULL,
    [duration_minutes] int NOT NULL,
    [configured_by_user_id] int NOT NULL,
    [scope_locked_at] datetime2(0) NULL,
    CONSTRAINT [PK_COURSE_EXAM] PRIMARY KEY ([course_exam_id]),
    CONSTRAINT [UQ_COURSE_EXAM_Cycle] UNIQUE ([course_exam_id], [exam_cycle_id]),
    CONSTRAINT [UQ_COURSE_EXAM_1] UNIQUE ([offering_id], [exam_cycle_id]),
    CONSTRAINT [CK_COURSE_EXAM_1] CHECK ([required_marks] > 0),
    CONSTRAINT [CK_COURSE_EXAM_2] CHECK ([duration_minutes] > 0)
);

CREATE TABLE [dbo].[EXAM_CLO] (
    [exam_clo_id] int IDENTITY(1,1) NOT NULL,
    [course_exam_id] int NOT NULL,
    [clo_id] int NOT NULL,
    CONSTRAINT [PK_EXAM_CLO] PRIMARY KEY ([exam_clo_id]),
    CONSTRAINT [UQ_EXAM_CLO_1] UNIQUE ([course_exam_id], [clo_id])
);

-- One row per required teaching assignment and exam, even when zero topics are covered.
-- DRAFT (or no header yet) means pending. SUBMITTED with zero covered rows is valid.
CREATE TABLE [dbo].[TOPIC_COVERAGE_SUBMISSION] (
    [coverage_submission_id] int IDENTITY(1,1) NOT NULL,
    [teaching_assignment_id] int NOT NULL,
    [course_exam_id] int NOT NULL,
    [submission_status] nvarchar(20) NOT NULL CONSTRAINT [DF_CoverageSubmission_Status] DEFAULT (N'DRAFT'),
    [submitted_by_user_id] int NULL,
    [submitted_at] datetime2(0) NULL,
    [row_version] rowversion NOT NULL,
    CONSTRAINT [PK_TOPIC_COVERAGE_SUBMISSION] PRIMARY KEY ([coverage_submission_id]),
    CONSTRAINT [UQ_CoverageSubmission_AssignmentExam] UNIQUE ([teaching_assignment_id], [course_exam_id]),
    CONSTRAINT [CK_CoverageSubmission_Status] CHECK (
        ([submission_status]=N'DRAFT' AND [submitted_by_user_id] IS NULL AND [submitted_at] IS NULL)
        OR ([submission_status]=N'SUBMITTED' AND [submitted_by_user_id] IS NOT NULL AND [submitted_at] IS NOT NULL)
    )
);

CREATE TABLE [dbo].[TOPIC_COVERAGE] (
    [coverage_id] int IDENTITY(1,1) NOT NULL,
    [teaching_assignment_id] int NOT NULL,
    [course_exam_id] int NOT NULL,
    [topic_id] int NOT NULL,
    [coverage_status] nvarchar(40) NOT NULL,
    CONSTRAINT [PK_TOPIC_COVERAGE] PRIMARY KEY ([coverage_id]),
    CONSTRAINT [UQ_TOPIC_COVERAGE_1] UNIQUE ([teaching_assignment_id], [course_exam_id], [topic_id]),
    CONSTRAINT [CK_TOPIC_COVERAGE_1] CHECK ([coverage_status] IN (N'NOT_STARTED',N'IN_PROGRESS',N'COVERED'))
);

CREATE TABLE [dbo].[PAPER] (
    [paper_id] int IDENTITY(1,1) NOT NULL,
    [course_exam_id] int NOT NULL,
    [workflow_status] nvarchar(40) NOT NULL,
    [archived_at] datetime2(0) NULL,
    [deleted_at] datetime2(0) NULL,
    [deleted_by_user_id] int NULL,
    CONSTRAINT [PK_PAPER] PRIMARY KEY ([paper_id]),
    CONSTRAINT [UQ_PAPER_1] UNIQUE ([course_exam_id]),
    CONSTRAINT [CK_PAPER_1] CHECK ([workflow_status] IN (N'ASSIGNED',N'DRAFT',N'SUBMITTED',N'HOD_REVIEWED',N'CHANGES_REQUESTED',N'APPROVED',N'RECEIVED',N'ARCHIVED')),
    CONSTRAINT [CK_PAPER_2] CHECK (([deleted_at] IS NULL AND [deleted_by_user_id] IS NULL) OR ([deleted_at] IS NOT NULL AND [deleted_by_user_id] IS NOT NULL))
);

CREATE TABLE [dbo].[PAPER_ASSIGNMENT] (
    [assignment_id] int IDENTITY(1,1) NOT NULL,
    [paper_id] int NOT NULL,
    [setter_user_id] int NOT NULL,
    [assigned_by_user_role_id] int NOT NULL,
    [assigned_at] datetime2(0) NOT NULL,
    [due_at] datetime2(0) NOT NULL,
    [ended_at] datetime2(0) NULL,
    CONSTRAINT [PK_PAPER_ASSIGNMENT] PRIMARY KEY ([assignment_id]),
    CONSTRAINT [CK_PAPER_ASSIGNMENT_1] CHECK ([due_at] >= [assigned_at]),
    CONSTRAINT [CK_PAPER_ASSIGNMENT_2] CHECK ([ended_at] IS NULL OR [ended_at] >= [assigned_at])
);

CREATE TABLE [dbo].[PAPER_PARTICIPANT] (
    [paper_id] int NOT NULL,
    [teacher_user_id] int NOT NULL,
    [joined_at] datetime2(0) NOT NULL,
    [left_at] datetime2(0) NULL,
    CONSTRAINT [PK_PAPER_PARTICIPANT] PRIMARY KEY ([paper_id], [teacher_user_id]),
    CONSTRAINT [CK_PAPER_PARTICIPANT_1] CHECK ([left_at] IS NULL OR [left_at] >= [joined_at])
);

CREATE TABLE [dbo].[PAPER_VERSION] (
    [paper_version_id] int IDENTITY(1,1) NOT NULL,
    [paper_id] int NOT NULL,
    [revision_number] int NOT NULL,
    [based_on_version_id] int NULL,
    [copied_from_version_id] int NULL,
    [created_by_user_id] int NOT NULL,
    [created_at] datetime2(0) NOT NULL,
    [revision_reason] nvarchar(500) NOT NULL,
    [instructions] nvarchar(max) NULL,
    [content_hash] nvarchar(256) NOT NULL,
    [required_marks_snapshot] decimal(10,2) NOT NULL,
    [duration_minutes_snapshot] int NOT NULL,
    [frozen_at] datetime2(0) NULL,
    [row_version] rowversion NOT NULL,
    CONSTRAINT [CK_PaperVersion_Marks] CHECK ([required_marks_snapshot] > 0),
    CONSTRAINT [CK_PaperVersion_Duration] CHECK ([duration_minutes_snapshot] > 0),
    CONSTRAINT [CK_PaperVersion_Frozen] CHECK ([frozen_at] IS NULL OR [frozen_at] >= [created_at]),
    CONSTRAINT [PK_PAPER_VERSION] PRIMARY KEY ([paper_version_id]),
    CONSTRAINT [UQ_PAPER_VERSION_1] UNIQUE ([paper_id], [revision_number]),
    CONSTRAINT [CK_PAPER_VERSION_1] CHECK ([revision_number] > 0)
);

CREATE TABLE [dbo].[PAPER_SUBMISSION] (
    [submission_id] int IDENTITY(1,1) NOT NULL,
    [paper_version_id] int NOT NULL,
    [submission_number] int NOT NULL,
    [submitted_by_user_id] int NOT NULL,
    [submitted_at] datetime2(0) NOT NULL,
    CONSTRAINT [PK_PAPER_SUBMISSION] PRIMARY KEY ([submission_id]),
    CONSTRAINT [UQ_PAPER_SUBMISSION_1] UNIQUE ([paper_version_id]),
    CONSTRAINT [CK_PAPER_SUBMISSION_1] CHECK ([submission_number] > 0)
);

CREATE TABLE [dbo].[QUESTION] (
    [question_id] int IDENTITY(1,1) NOT NULL,
    [paper_id] int NOT NULL,
    [author_user_id] int NOT NULL,
    [source_paper_item_id] int NULL,
    [created_at] datetime2(0) NOT NULL,
    [deleted_at] datetime2(0) NULL,
    [deleted_by_user_id] int NULL,
    CONSTRAINT [PK_QUESTION] PRIMARY KEY ([question_id]),
    CONSTRAINT [CK_QUESTION_1] CHECK (([deleted_at] IS NULL AND [deleted_by_user_id] IS NULL) OR ([deleted_at] IS NOT NULL AND [deleted_by_user_id] IS NOT NULL))
);

CREATE TABLE [dbo].[QUESTION_VERSION] (
    [question_version_id] int IDENTITY(1,1) NOT NULL,
    [question_id] int NOT NULL,
    [revision_number] int NOT NULL,
    [prompt_text] nvarchar(max) NOT NULL,
    [difficulty] nvarchar(40) NOT NULL,
    [created_by_user_id] int NOT NULL,
    [created_at] datetime2(0) NOT NULL,
    CONSTRAINT [PK_QUESTION_VERSION] PRIMARY KEY ([question_version_id]),
    CONSTRAINT [UQ_QUESTION_VERSION_1] UNIQUE ([question_id], [revision_number]),
    CONSTRAINT [CK_QUESTION_VERSION_1] CHECK ([difficulty] IN (N'EASY',N'MEDIUM',N'HARD')),
    CONSTRAINT [CK_QUESTION_VERSION_2] CHECK ([revision_number] > 0)
);

CREATE TABLE [dbo].[QUESTION_PART] (
    [question_part_id] int IDENTITY(1,1) NOT NULL,
    [question_version_id] int NOT NULL,
    [parent_part_id] int NULL,
    [part_kind] nvarchar(10) NOT NULL CONSTRAINT [DF_QuestionPart_Kind] DEFAULT (N'ITEM'),
    [difficulty] nvarchar(40) NULL,
    [part_label] nvarchar(200) NOT NULL,
    [part_order] int NOT NULL,
    [part_text] nvarchar(max) NOT NULL,
    [topic_id] int NULL,
    [marks] decimal(10,2) NULL,
    CONSTRAINT [PK_QUESTION_PART] PRIMARY KEY ([question_part_id]),
    CONSTRAINT [UQ_QUESTION_PART_1] UNIQUE ([question_version_id], [parent_part_id], [part_order]),
    CONSTRAINT [CK_QUESTION_PART_1] CHECK (
        ([part_kind]=N'ITEM' AND [marks] IS NOT NULL AND [marks] > 0
         AND [topic_id] IS NOT NULL AND [difficulty] IS NOT NULL AND [difficulty] IN (N'EASY',N'MEDIUM',N'HARD'))
        OR ([part_kind]=N'GROUP' AND [marks] IS NULL AND [topic_id] IS NULL AND [difficulty] IS NULL)
    ),
    CONSTRAINT [CK_QuestionPart_Parent] CHECK ([parent_part_id] IS NULL OR [parent_part_id] <> [question_part_id]),
    CONSTRAINT [CK_QUESTION_PART_2] CHECK ([part_order] > 0)
);

CREATE TABLE dbo.CLO_MAPPING (
 mapping_id int IDENTITY(1,1) PRIMARY KEY,
 question_version_id int NOT NULL,
 question_part_id int NULL,
 exam_clo_id int NOT NULL,
 mapped_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 UNIQUE (question_version_id, question_part_id, exam_clo_id)
);

CREATE TABLE [dbo].[PAPER_ITEM] (
    [paper_item_id] int IDENTITY(1,1) NOT NULL,
    [paper_version_id] int NOT NULL,
    [question_version_id] int NOT NULL,
    [placement] nvarchar(40) NOT NULL,
    [sort_order] int NOT NULL,
    [display_number] nvarchar(200) NULL,
    CONSTRAINT [PK_PAPER_ITEM] PRIMARY KEY ([paper_item_id]),
    CONSTRAINT [UQ_PAPER_ITEM_1] UNIQUE ([paper_version_id], [placement], [sort_order]),
    CONSTRAINT [UQ_PAPER_ITEM_2] UNIQUE ([paper_version_id], [question_version_id]),
    CONSTRAINT [CK_PAPER_ITEM_1] CHECK ([placement] IN (N'MAIN',N'EXTRA')),
    CONSTRAINT [CK_PAPER_ITEM_2] CHECK ([sort_order] > 0)
);

CREATE TABLE [dbo].[REVIEW] (
    [review_id] int IDENTITY(1,1) NOT NULL,
    [submission_id] int NOT NULL,
    [reviewed_version_id] int NOT NULL,
    [reviewer_user_id] int NOT NULL,
    [reviewer_user_role_id] int NULL,
    [delegation_id] int NULL,
    [review_stage] nvarchar(40) NOT NULL,
    [decision] nvarchar(40) NOT NULL,
    [feedback] nvarchar(max) NULL,
    [reviewed_at] datetime2(0) NOT NULL,
    CONSTRAINT [PK_REVIEW] PRIMARY KEY ([review_id]),
    CONSTRAINT [UQ_Review_SubmissionStage] UNIQUE ([submission_id], [review_stage]),
    CONSTRAINT [CK_Review_ChangeFeedback] CHECK ([decision] <> N'CHANGES_REQUESTED'
        OR ([feedback] IS NOT NULL AND LEN(LTRIM(RTRIM([feedback]))) > 0)),
    CONSTRAINT [CK_Review_DelegationStage] CHECK ([delegation_id] IS NULL OR [review_stage]=N'DIRECTOR'),
    CONSTRAINT [CK_REVIEW_1] CHECK (([review_stage]=N'HOD' AND [decision] IN (N'APPROVED',N'CHANGES_REQUESTED')) OR ([review_stage]=N'DIRECTOR' AND [decision] IN (N'APPROVED',N'CHANGES_REQUESTED'))),
    CONSTRAINT [CK_REVIEW_2] CHECK (([reviewer_user_role_id] IS NOT NULL AND [delegation_id] IS NULL) OR ([reviewer_user_role_id] IS NULL AND [delegation_id] IS NOT NULL))
);

CREATE TABLE [dbo].[COMMENT] (
    [comment_id] int IDENTITY(1,1) NOT NULL,
    [paper_version_id] int NOT NULL,
    [paper_item_id] int NULL,
    [parent_comment_id] int NULL,
    [author_user_id] int NOT NULL,
    [target_type] nvarchar(40) NOT NULL,
    [comment_text] nvarchar(max) NOT NULL,
    [created_at] datetime2(0) NOT NULL,
    [acknowledged_by_user_id] int NULL,
    [acknowledged_at] datetime2(0) NULL,
    CONSTRAINT [PK_COMMENT] PRIMARY KEY ([comment_id]),
    CONSTRAINT [CK_COMMENT_1] CHECK ([target_type] IN (N'PAPER',N'QUESTION')),
    CONSTRAINT [CK_COMMENT_2] CHECK (([target_type]=N'PAPER' AND [paper_item_id] IS NULL) OR ([target_type]=N'QUESTION' AND [paper_item_id] IS NOT NULL))
);

CREATE TABLE [dbo].[PRINT_EXPORT] (
    [print_export_id] int IDENTITY(1,1) NOT NULL,
    [approval_review_id] int NOT NULL,
    [requested_by_user_id] int NOT NULL,
    [file_asset_id] int NOT NULL,
    [generated_at] datetime2(0) NOT NULL,
    CONSTRAINT [PK_PRINT_EXPORT] PRIMARY KEY ([print_export_id])
);

CREATE TABLE [dbo].[PHYSICAL_RECEIPT] (
    [receipt_id] int IDENTITY(1,1) NOT NULL,
    [approval_review_id] int NOT NULL,
    [received_by_user_id] int NOT NULL,
    [delivered_by_user_id] int NOT NULL,
    [received_at] datetime2(0) NOT NULL,
    [seal_status] nvarchar(40) NOT NULL,
    [remarks] nvarchar(max) NULL,
    CONSTRAINT [PK_PHYSICAL_RECEIPT] PRIMARY KEY ([receipt_id]),
    CONSTRAINT [UQ_PHYSICAL_RECEIPT_1] UNIQUE ([approval_review_id]),
    CONSTRAINT [CK_PHYSICAL_RECEIPT_1] CHECK ([seal_status]=N'SEALED')
);

CREATE TABLE [dbo].[SIMILARITY_RUN] (
    [similarity_run_id] int IDENTITY(1,1) NOT NULL,
    [paper_version_id] int NOT NULL,
    [match_mode] nvarchar(20) NOT NULL CONSTRAINT [DF_SimilarityRun_Mode] DEFAULT (N'EXACT'),
    CONSTRAINT [CK_SimilarityRun_Mode] CHECK ([match_mode] IN (N'EXACT',N'SEMANTIC')),
    [algorithm_version] nvarchar(200) NOT NULL,
    [corpus_scope] nvarchar(max) NOT NULL,
    [corpus_hash] nvarchar(256) NOT NULL,
    [aggregation_method] nvarchar(200) NOT NULL,
    [run_status] nvarchar(40) NOT NULL,
    [overall_percent] decimal(10,2) NULL,
    [computed_at] datetime2(0) NULL,
    CONSTRAINT [PK_SIMILARITY_RUN] PRIMARY KEY ([similarity_run_id]),
    CONSTRAINT [CK_SIMILARITY_RUN_1] CHECK ([run_status] IN (N'PENDING',N'COMPLETED',N'FAILED')),
    CONSTRAINT [CK_SIMILARITY_RUN_2] CHECK ([overall_percent] IS NULL OR [overall_percent] BETWEEN 0 AND 100)
);

CREATE TABLE [dbo].[QUESTION_MATCH] (
    [question_match_id] int IDENTITY(1,1) NOT NULL,
    [similarity_run_id] int NOT NULL,
    [current_item_id] int NOT NULL,
    [source_item_id] int NOT NULL,
    [similarity_percent] decimal(10,2) NOT NULL,
    CONSTRAINT [PK_QUESTION_MATCH] PRIMARY KEY ([question_match_id]),
    CONSTRAINT [UQ_QUESTION_MATCH_1] UNIQUE ([similarity_run_id], [current_item_id], [source_item_id]),
    CONSTRAINT [CK_QUESTION_MATCH_1] CHECK ([similarity_percent] BETWEEN 0 AND 100),
    CONSTRAINT [CK_QUESTION_MATCH_2] CHECK ([current_item_id] <> [source_item_id])
);

CREATE TABLE [dbo].[PAPER_MATCH] (
    [paper_match_id] int IDENTITY(1,1) NOT NULL,
    [similarity_run_id] int NOT NULL,
    [source_paper_version_id] int NOT NULL,
    [similarity_percent] decimal(10,2) NOT NULL,
    CONSTRAINT [PK_PAPER_MATCH] PRIMARY KEY ([paper_match_id]),
    CONSTRAINT [UQ_PAPER_MATCH_1] UNIQUE ([similarity_run_id], [source_paper_version_id]),
    CONSTRAINT [CK_PAPER_MATCH_1] CHECK ([similarity_percent] BETWEEN 0 AND 100)
);

CREATE TABLE [dbo].[FILE_ASSET] (
    [file_asset_id] int IDENTITY(1,1) NOT NULL,
    [uploaded_by_user_id] int NOT NULL,
    [storage_key] nvarchar(256) NOT NULL,
    [original_name] nvarchar(256) NOT NULL,
    [mime_type] nvarchar(128) NOT NULL,
    [checksum] nvarchar(256) NOT NULL,
    [created_at] datetime2(0) NOT NULL,
    CONSTRAINT [PK_FILE_ASSET] PRIMARY KEY ([file_asset_id]),
    CONSTRAINT [UQ_FILE_ASSET_1] UNIQUE ([storage_key])
);

CREATE TABLE [dbo].[QUESTION_ATTACHMENT] (
    [attachment_id] int IDENTITY(1,1) NOT NULL,
    [question_version_id] int NOT NULL,
    [question_part_id] int NULL,
    [file_asset_id] int NOT NULL,
    [display_order] int NOT NULL,
    CONSTRAINT [PK_QUESTION_ATTACHMENT] PRIMARY KEY ([attachment_id])
);

CREATE TABLE [dbo].[IMPORT_BATCH] (
    [import_batch_id] int IDENTITY(1,1) NOT NULL,
    [file_asset_id] int NOT NULL,
    [imported_by_user_id] int NOT NULL,
    [import_status] nvarchar(40) NOT NULL,
    [rows_added] int NOT NULL,
    [rows_updated] int NOT NULL,
    [rows_failed] int NOT NULL,
    [started_at] datetime2(0) NOT NULL,
    [completed_at] datetime2(0) NULL,
    CONSTRAINT [PK_IMPORT_BATCH] PRIMARY KEY ([import_batch_id]),
    CONSTRAINT [CK_IMPORT_BATCH_1] CHECK ([import_status] IN (N'PENDING',N'COMPLETED',N'PARTIAL',N'FAILED')),
    CONSTRAINT [CK_IMPORT_BATCH_2] CHECK ([rows_added] >= 0 AND [rows_updated] >= 0 AND [rows_failed] >= 0)
);

CREATE TABLE [dbo].[IMPORT_ERROR] (
    [import_error_id] int IDENTITY(1,1) NOT NULL,
    [import_batch_id] int NOT NULL,
    [sheet_name] nvarchar(200) NOT NULL,
    [row_number] int NOT NULL,
    [column_name] nvarchar(200) NULL,
    [error_message] nvarchar(max) NOT NULL,
    CONSTRAINT [PK_IMPORT_ERROR] PRIMARY KEY ([import_error_id]),
    CONSTRAINT [CK_IMPORT_ERROR_1] CHECK ([row_number] > 0)
);

CREATE TABLE [dbo].[WISHLIST] (
    [wishlist_id] int IDENTITY(1,1) NOT NULL,
    [owner_user_id] int NOT NULL,
    [course_id] int NULL,
    [paper_id] int NULL,
    [title] nvarchar(500) NOT NULL,
    [note_text] nvarchar(max) NULL,
    [is_done] bit NOT NULL CONSTRAINT [DF_WISHLIST_is_done] DEFAULT (0),
    [due_at] datetime2(0) NULL,
    [deleted_at] datetime2(0) NULL,
    [deleted_by_user_id] int NULL,
    CONSTRAINT [PK_WISHLIST] PRIMARY KEY ([wishlist_id]),
    CONSTRAINT [CK_WISHLIST_1] CHECK (([deleted_at] IS NULL AND [deleted_by_user_id] IS NULL) OR ([deleted_at] IS NOT NULL AND [deleted_by_user_id] IS NOT NULL))
);

CREATE TABLE [dbo].[NOTIFICATION] (
    [notification_id] int IDENTITY(1,1) NOT NULL,
    [recipient_user_id] int NOT NULL,
    [paper_id] int NULL,
    [delegation_id] int NULL,
    [event_type] nvarchar(40) NOT NULL,
    [message_text] nvarchar(max) NOT NULL,
    [created_at] datetime2(0) NOT NULL,
    [read_at] datetime2(0) NULL,
    CONSTRAINT [PK_NOTIFICATION] PRIMARY KEY ([notification_id])
);

CREATE TABLE [dbo].[AUDIT_EVENT] (
    [audit_event_id] int IDENTITY(1,1) NOT NULL,
    [actor_user_id] int NULL,
    [delegation_id] int NULL,
    [entity_type] nvarchar(40) NOT NULL,
    [entity_key] nvarchar(200) NOT NULL,
    [action] nvarchar(40) NOT NULL,
    [before_data] nvarchar(max) NULL,
    [after_data] nvarchar(max) NULL,
    [occurred_at] datetime2(0) NOT NULL,
    CONSTRAINT [PK_AUDIT_EVENT] PRIMARY KEY ([audit_event_id]),
    CONSTRAINT [CK_AUDIT_EVENT_1] CHECK ([before_data] IS NULL OR ISJSON([before_data])=1),
    CONSTRAINT [CK_AUDIT_EVENT_2] CHECK ([after_data] IS NULL OR ISJSON([after_data])=1)
);

CREATE TABLE [dbo].[DATESHEET] (
    [datesheet_id] int IDENTITY(1,1) NOT NULL,
    [exam_cycle_id] int NOT NULL,
    [import_batch_id] int NULL,
    [revision_number] int NOT NULL,
    [status] nvarchar(20) NOT NULL CONSTRAINT [DF_DATESHEET_status] DEFAULT (N'DRAFT'),
    [published_by_user_id] int NULL,
    [published_at] datetime2(0) NULL,
    CONSTRAINT [PK_DATESHEET] PRIMARY KEY ([datesheet_id]),
    CONSTRAINT [UQ_DATESHEET_1] UNIQUE ([exam_cycle_id], [revision_number]),
    CONSTRAINT [UQ_DATESHEET_Cycle] UNIQUE ([datesheet_id], [exam_cycle_id]),
    CONSTRAINT [CK_DATESHEET_1] CHECK ([revision_number] > 0),
    CONSTRAINT [CK_DATESHEET_Status] CHECK ([status] IN (N'DRAFT', N'PUBLISHED', N'SUPERSEDED')),
    CONSTRAINT [CK_DATESHEET_Publication] CHECK (
        ([status] = N'DRAFT' AND [published_at] IS NULL AND [published_by_user_id] IS NULL)
        OR ([status] IN (N'PUBLISHED', N'SUPERSEDED') AND [published_at] IS NOT NULL AND [published_by_user_id] IS NOT NULL)
    )
);

CREATE TABLE [dbo].[EXAM_SCHEDULE] (
    [schedule_id] int IDENTITY(1,1) NOT NULL,
    [datesheet_id] int NOT NULL,
    [course_exam_id] int NOT NULL,
    [exam_cycle_id] int NOT NULL,
    [exam_date] date NOT NULL,
    [start_time] time(0) NOT NULL,
    [end_time] time(0) NOT NULL,
    CONSTRAINT [PK_EXAM_SCHEDULE] PRIMARY KEY ([schedule_id]),
    CONSTRAINT [UQ_EXAM_SCHEDULE_1] UNIQUE ([datesheet_id], [course_exam_id]),
    CONSTRAINT [CK_EXAM_SCHEDULE_1] CHECK ([end_time] > [start_time])
);

CREATE TABLE [dbo].[SYSTEM_SETTINGS] (
    [settings_id] int NOT NULL,
    [active_exam_cycle_id] int NULL,
    [active_datesheet_id] int NULL,
    [updated_by_user_id] int NULL,
    [updated_at] datetime2(0) NULL,
    CONSTRAINT [PK_SYSTEM_SETTINGS] PRIMARY KEY ([settings_id]),
    CONSTRAINT [CK_SYSTEM_SETTINGS_SingleRow] CHECK ([settings_id] = 1),
    CONSTRAINT [CK_SYSTEM_SETTINGS_ActivePair] CHECK (
        ([active_exam_cycle_id] IS NULL AND [active_datesheet_id] IS NULL)
        OR ([active_exam_cycle_id] IS NOT NULL AND [active_datesheet_id] IS NOT NULL)
    ),
    CONSTRAINT [CK_SYSTEM_SETTINGS_UpdatedPair] CHECK (
        ([updated_by_user_id] IS NULL AND [updated_at] IS NULL)
        OR ([updated_by_user_id] IS NOT NULL AND [updated_at] IS NOT NULL)
    ),
    CONSTRAINT [CK_SYSTEM_SETTINGS_ActiveAudit] CHECK (
        [active_exam_cycle_id] IS NULL
        OR ([updated_by_user_id] IS NOT NULL AND [updated_at] IS NOT NULL)
    )
);

-- Add FKs after all tables exist (Question <-> PaperItem is a cycle).
ALTER TABLE [dbo].[APP_USER] WITH CHECK ADD CONSTRAINT [FK_APP_USER_home_department_id] FOREIGN KEY ([home_department_id]) REFERENCES [dbo].[DEPARTMENT] ([department_id]);
ALTER TABLE [dbo].[USER_ROLE] WITH CHECK ADD CONSTRAINT [FK_USER_ROLE_user_id] FOREIGN KEY ([user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[USER_ROLE] WITH CHECK ADD CONSTRAINT [FK_USER_ROLE_role_id] FOREIGN KEY ([role_id]) REFERENCES [dbo].[ROLE] ([role_id]);
ALTER TABLE [dbo].[USER_ROLE] WITH CHECK ADD CONSTRAINT [FK_USER_ROLE_department_id] FOREIGN KEY ([department_id]) REFERENCES [dbo].[DEPARTMENT] ([department_id]);
ALTER TABLE [dbo].[DIRECTOR_DELEGATION] WITH CHECK ADD CONSTRAINT [FK_DIRECTOR_DELEGATION_grantor_user_role_id] FOREIGN KEY ([grantor_user_role_id]) REFERENCES [dbo].[USER_ROLE] ([user_role_id]);
ALTER TABLE [dbo].[DIRECTOR_DELEGATION] WITH CHECK ADD CONSTRAINT [FK_DIRECTOR_DELEGATION_delegate_user_id] FOREIGN KEY ([delegate_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[DIRECTOR_DELEGATION] WITH CHECK ADD CONSTRAINT [FK_DIRECTOR_DELEGATION_revoked_by_user_id] FOREIGN KEY ([revoked_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PROGRAM] WITH CHECK ADD CONSTRAINT [FK_PROGRAM_department_id] FOREIGN KEY ([department_id]) REFERENCES [dbo].[DEPARTMENT] ([department_id]);
ALTER TABLE [dbo].[SECTION] WITH CHECK ADD CONSTRAINT [FK_SECTION_program_id] FOREIGN KEY ([program_id]) REFERENCES [dbo].[PROGRAM] ([program_id]);
ALTER TABLE [dbo].[SECTION] WITH CHECK ADD CONSTRAINT [FK_SECTION_session_id] FOREIGN KEY ([session_id]) REFERENCES [dbo].[ACADEMIC_SESSION] ([session_id]);
ALTER TABLE [dbo].[COURSE] WITH CHECK ADD CONSTRAINT [FK_COURSE_owner_department_id] FOREIGN KEY ([owner_department_id]) REFERENCES [dbo].[DEPARTMENT] ([department_id]);
ALTER TABLE [dbo].[COURSE_OUTLINE] WITH CHECK ADD CONSTRAINT [FK_COURSE_OUTLINE_course_id] FOREIGN KEY ([course_id]) REFERENCES [dbo].[COURSE] ([course_id]);
ALTER TABLE [dbo].[COURSE_OFFERING] WITH CHECK ADD CONSTRAINT [FK_COURSE_OFFERING_course_id] FOREIGN KEY ([course_id]) REFERENCES [dbo].[COURSE] ([course_id]);
ALTER TABLE [dbo].[COURSE_OFFERING] WITH CHECK ADD CONSTRAINT [FK_COURSE_OFFERING_outline_id] FOREIGN KEY ([outline_id]) REFERENCES [dbo].[COURSE_OUTLINE] ([outline_id]);
ALTER TABLE [dbo].[COURSE_OFFERING] WITH CHECK ADD CONSTRAINT [FK_COURSE_OFFERING_session_id] FOREIGN KEY ([session_id]) REFERENCES [dbo].[ACADEMIC_SESSION] ([session_id]);
ALTER TABLE [dbo].[COURSE_OFFERING] WITH CHECK ADD CONSTRAINT [FK_COURSE_OFFERING_lead_department_id] FOREIGN KEY ([lead_department_id]) REFERENCES [dbo].[DEPARTMENT] ([department_id]);
ALTER TABLE [dbo].[OFFERING_SECTION] WITH CHECK ADD CONSTRAINT [FK_OFFERING_SECTION_offering_id] FOREIGN KEY ([offering_id]) REFERENCES [dbo].[COURSE_OFFERING] ([offering_id]);
ALTER TABLE [dbo].[OFFERING_SECTION] WITH CHECK ADD CONSTRAINT [FK_OFFERING_SECTION_section_id] FOREIGN KEY ([section_id]) REFERENCES [dbo].[SECTION] ([section_id]);
ALTER TABLE [dbo].[TEACHING_ASSIGNMENT] WITH CHECK ADD CONSTRAINT [FK_TEACHING_ASSIGNMENT_offering_section_id] FOREIGN KEY ([offering_section_id]) REFERENCES [dbo].[OFFERING_SECTION] ([offering_section_id]);
ALTER TABLE [dbo].[TEACHING_ASSIGNMENT] WITH CHECK ADD CONSTRAINT [FK_TEACHING_ASSIGNMENT_teacher_user_id] FOREIGN KEY ([teacher_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[TOPIC] WITH CHECK ADD CONSTRAINT [FK_TOPIC_outline_id] FOREIGN KEY ([outline_id]) REFERENCES [dbo].[COURSE_OUTLINE] ([outline_id]);
ALTER TABLE [dbo].[CLO] WITH CHECK ADD CONSTRAINT [FK_CLO_outline_id] FOREIGN KEY ([outline_id]) REFERENCES [dbo].[COURSE_OUTLINE] ([outline_id]);
ALTER TABLE [dbo].[TOPIC_CLO] WITH CHECK ADD CONSTRAINT [FK_TOPIC_CLO_topic_id] FOREIGN KEY ([topic_id]) REFERENCES [dbo].[TOPIC] ([topic_id]);
ALTER TABLE [dbo].[TOPIC_CLO] WITH CHECK ADD CONSTRAINT [FK_TOPIC_CLO_clo_id] FOREIGN KEY ([clo_id]) REFERENCES [dbo].[CLO] ([clo_id]);
ALTER TABLE [dbo].[EXAM_CYCLE] WITH CHECK ADD CONSTRAINT [FK_EXAM_CYCLE_session_id] FOREIGN KEY ([session_id]) REFERENCES [dbo].[ACADEMIC_SESSION] ([session_id]);
ALTER TABLE [dbo].[COURSE_EXAM] WITH CHECK ADD CONSTRAINT [FK_COURSE_EXAM_offering_id] FOREIGN KEY ([offering_id]) REFERENCES [dbo].[COURSE_OFFERING] ([offering_id]);
ALTER TABLE [dbo].[COURSE_EXAM] WITH CHECK ADD CONSTRAINT [FK_COURSE_EXAM_exam_cycle_id] FOREIGN KEY ([exam_cycle_id]) REFERENCES [dbo].[EXAM_CYCLE] ([exam_cycle_id]);
ALTER TABLE [dbo].[COURSE_EXAM] WITH CHECK ADD CONSTRAINT [FK_COURSE_EXAM_configured_by_user_id] FOREIGN KEY ([configured_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[EXAM_CLO] WITH CHECK ADD CONSTRAINT [FK_EXAM_CLO_course_exam_id] FOREIGN KEY ([course_exam_id]) REFERENCES [dbo].[COURSE_EXAM] ([course_exam_id]);
ALTER TABLE [dbo].[EXAM_CLO] WITH CHECK ADD CONSTRAINT [FK_EXAM_CLO_clo_id] FOREIGN KEY ([clo_id]) REFERENCES [dbo].[CLO] ([clo_id]);
ALTER TABLE [dbo].[TOPIC_COVERAGE] WITH CHECK ADD CONSTRAINT [FK_TOPIC_COVERAGE_teaching_assignment_id] FOREIGN KEY ([teaching_assignment_id]) REFERENCES [dbo].[TEACHING_ASSIGNMENT] ([teaching_assignment_id]);
ALTER TABLE [dbo].[TOPIC_COVERAGE] WITH CHECK ADD CONSTRAINT [FK_TOPIC_COVERAGE_course_exam_id] FOREIGN KEY ([course_exam_id]) REFERENCES [dbo].[COURSE_EXAM] ([course_exam_id]);
ALTER TABLE [dbo].[TOPIC_COVERAGE] WITH CHECK ADD CONSTRAINT [FK_TOPIC_COVERAGE_topic_id] FOREIGN KEY ([topic_id]) REFERENCES [dbo].[TOPIC] ([topic_id]);
ALTER TABLE [dbo].[PAPER] WITH CHECK ADD CONSTRAINT [FK_PAPER_course_exam_id] FOREIGN KEY ([course_exam_id]) REFERENCES [dbo].[COURSE_EXAM] ([course_exam_id]);
ALTER TABLE [dbo].[PAPER] WITH CHECK ADD CONSTRAINT [FK_PAPER_deleted_by_user_id] FOREIGN KEY ([deleted_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PAPER_ASSIGNMENT] WITH CHECK ADD CONSTRAINT [FK_PAPER_ASSIGNMENT_paper_id] FOREIGN KEY ([paper_id]) REFERENCES [dbo].[PAPER] ([paper_id]);
ALTER TABLE [dbo].[PAPER_ASSIGNMENT] WITH CHECK ADD CONSTRAINT [FK_PAPER_ASSIGNMENT_setter_user_id] FOREIGN KEY ([setter_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PAPER_ASSIGNMENT] WITH CHECK ADD CONSTRAINT [FK_PAPER_ASSIGNMENT_assigned_by_user_role_id] FOREIGN KEY ([assigned_by_user_role_id]) REFERENCES [dbo].[USER_ROLE] ([user_role_id]);
ALTER TABLE [dbo].[PAPER_PARTICIPANT] WITH CHECK ADD CONSTRAINT [FK_PAPER_PARTICIPANT_paper_id] FOREIGN KEY ([paper_id]) REFERENCES [dbo].[PAPER] ([paper_id]);
ALTER TABLE [dbo].[PAPER_PARTICIPANT] WITH CHECK ADD CONSTRAINT [FK_PAPER_PARTICIPANT_teacher_user_id] FOREIGN KEY ([teacher_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PAPER_VERSION] WITH CHECK ADD CONSTRAINT [FK_PAPER_VERSION_paper_id] FOREIGN KEY ([paper_id]) REFERENCES [dbo].[PAPER] ([paper_id]);
ALTER TABLE [dbo].[PAPER_VERSION] WITH CHECK ADD CONSTRAINT [FK_PAPER_VERSION_based_on_version_id] FOREIGN KEY ([based_on_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[PAPER_VERSION] WITH CHECK ADD CONSTRAINT [FK_PAPER_VERSION_copied_from_version_id] FOREIGN KEY ([copied_from_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[PAPER_VERSION] WITH CHECK ADD CONSTRAINT [FK_PAPER_VERSION_created_by_user_id] FOREIGN KEY ([created_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PAPER_SUBMISSION] WITH CHECK ADD CONSTRAINT [FK_PAPER_SUBMISSION_paper_version_id] FOREIGN KEY ([paper_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[PAPER_SUBMISSION] WITH CHECK ADD CONSTRAINT [FK_PAPER_SUBMISSION_submitted_by_user_id] FOREIGN KEY ([submitted_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[QUESTION] WITH CHECK ADD CONSTRAINT [FK_QUESTION_paper_id] FOREIGN KEY ([paper_id]) REFERENCES [dbo].[PAPER] ([paper_id]);
ALTER TABLE [dbo].[QUESTION] WITH CHECK ADD CONSTRAINT [FK_QUESTION_author_user_id] FOREIGN KEY ([author_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[QUESTION] WITH CHECK ADD CONSTRAINT [FK_QUESTION_source_paper_item_id] FOREIGN KEY ([source_paper_item_id]) REFERENCES [dbo].[PAPER_ITEM] ([paper_item_id]);
ALTER TABLE [dbo].[QUESTION] WITH CHECK ADD CONSTRAINT [FK_QUESTION_deleted_by_user_id] FOREIGN KEY ([deleted_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[QUESTION_VERSION] WITH CHECK ADD CONSTRAINT [FK_QUESTION_VERSION_question_id] FOREIGN KEY ([question_id]) REFERENCES [dbo].[QUESTION] ([question_id]);
ALTER TABLE [dbo].[QUESTION_VERSION] WITH CHECK ADD CONSTRAINT [FK_QUESTION_VERSION_created_by_user_id] FOREIGN KEY ([created_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[QUESTION_PART] WITH CHECK ADD CONSTRAINT [FK_QUESTION_PART_question_version_id] FOREIGN KEY ([question_version_id]) REFERENCES [dbo].[QUESTION_VERSION] ([question_version_id]);
ALTER TABLE [dbo].[QUESTION_PART] WITH CHECK ADD CONSTRAINT [FK_QUESTION_PART_topic_id] FOREIGN KEY ([topic_id]) REFERENCES [dbo].[TOPIC] ([topic_id]);
ALTER TABLE [dbo].[PAPER_ITEM] WITH CHECK ADD CONSTRAINT [FK_PAPER_ITEM_paper_version_id] FOREIGN KEY ([paper_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[PAPER_ITEM] WITH CHECK ADD CONSTRAINT [FK_PAPER_ITEM_question_version_id] FOREIGN KEY ([question_version_id]) REFERENCES [dbo].[QUESTION_VERSION] ([question_version_id]);
ALTER TABLE [dbo].[REVIEW] WITH CHECK ADD CONSTRAINT [FK_REVIEW_submission_id] FOREIGN KEY ([submission_id]) REFERENCES [dbo].[PAPER_SUBMISSION] ([submission_id]);
ALTER TABLE [dbo].[REVIEW] WITH CHECK ADD CONSTRAINT [FK_REVIEW_reviewed_version_id] FOREIGN KEY ([reviewed_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[REVIEW] WITH CHECK ADD CONSTRAINT [FK_REVIEW_reviewer_user_id] FOREIGN KEY ([reviewer_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[REVIEW] WITH CHECK ADD CONSTRAINT [FK_REVIEW_reviewer_user_role_id] FOREIGN KEY ([reviewer_user_role_id]) REFERENCES [dbo].[USER_ROLE] ([user_role_id]);
ALTER TABLE [dbo].[REVIEW] WITH CHECK ADD CONSTRAINT [FK_REVIEW_delegation_id] FOREIGN KEY ([delegation_id]) REFERENCES [dbo].[DIRECTOR_DELEGATION] ([delegation_id]);
ALTER TABLE [dbo].[COMMENT] WITH CHECK ADD CONSTRAINT [FK_COMMENT_paper_version_id] FOREIGN KEY ([paper_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[COMMENT] WITH CHECK ADD CONSTRAINT [FK_COMMENT_paper_item_id] FOREIGN KEY ([paper_item_id]) REFERENCES [dbo].[PAPER_ITEM] ([paper_item_id]);
ALTER TABLE [dbo].[COMMENT] WITH CHECK ADD CONSTRAINT [FK_COMMENT_parent_comment_id] FOREIGN KEY ([parent_comment_id]) REFERENCES [dbo].[COMMENT] ([comment_id]);
ALTER TABLE [dbo].[COMMENT] WITH CHECK ADD CONSTRAINT [FK_COMMENT_author_user_id] FOREIGN KEY ([author_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[COMMENT] WITH CHECK ADD CONSTRAINT [FK_COMMENT_acknowledged_by_user_id] FOREIGN KEY ([acknowledged_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PRINT_EXPORT] WITH CHECK ADD CONSTRAINT [FK_PRINT_EXPORT_approval_review_id] FOREIGN KEY ([approval_review_id]) REFERENCES [dbo].[REVIEW] ([review_id]);
ALTER TABLE [dbo].[PRINT_EXPORT] WITH CHECK ADD CONSTRAINT [FK_PRINT_EXPORT_requested_by_user_id] FOREIGN KEY ([requested_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PRINT_EXPORT] WITH CHECK ADD CONSTRAINT [FK_PRINT_EXPORT_file_asset_id] FOREIGN KEY ([file_asset_id]) REFERENCES [dbo].[FILE_ASSET] ([file_asset_id]);
ALTER TABLE [dbo].[PHYSICAL_RECEIPT] WITH CHECK ADD CONSTRAINT [FK_PHYSICAL_RECEIPT_approval_review_id] FOREIGN KEY ([approval_review_id]) REFERENCES [dbo].[REVIEW] ([review_id]);
ALTER TABLE [dbo].[PHYSICAL_RECEIPT] WITH CHECK ADD CONSTRAINT [FK_PHYSICAL_RECEIPT_received_by_user_id] FOREIGN KEY ([received_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[PHYSICAL_RECEIPT] WITH CHECK ADD CONSTRAINT [FK_PHYSICAL_RECEIPT_delivered_by_user_id] FOREIGN KEY ([delivered_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[SIMILARITY_RUN] WITH CHECK ADD CONSTRAINT [FK_SIMILARITY_RUN_paper_version_id] FOREIGN KEY ([paper_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[QUESTION_MATCH] WITH CHECK ADD CONSTRAINT [FK_QUESTION_MATCH_similarity_run_id] FOREIGN KEY ([similarity_run_id]) REFERENCES [dbo].[SIMILARITY_RUN] ([similarity_run_id]);
ALTER TABLE [dbo].[QUESTION_MATCH] WITH CHECK ADD CONSTRAINT [FK_QUESTION_MATCH_current_item_id] FOREIGN KEY ([current_item_id]) REFERENCES [dbo].[PAPER_ITEM] ([paper_item_id]);
ALTER TABLE [dbo].[QUESTION_MATCH] WITH CHECK ADD CONSTRAINT [FK_QUESTION_MATCH_source_item_id] FOREIGN KEY ([source_item_id]) REFERENCES [dbo].[PAPER_ITEM] ([paper_item_id]);
ALTER TABLE [dbo].[PAPER_MATCH] WITH CHECK ADD CONSTRAINT [FK_PAPER_MATCH_similarity_run_id] FOREIGN KEY ([similarity_run_id]) REFERENCES [dbo].[SIMILARITY_RUN] ([similarity_run_id]);
ALTER TABLE [dbo].[PAPER_MATCH] WITH CHECK ADD CONSTRAINT [FK_PAPER_MATCH_source_paper_version_id] FOREIGN KEY ([source_paper_version_id]) REFERENCES [dbo].[PAPER_VERSION] ([paper_version_id]);
ALTER TABLE [dbo].[FILE_ASSET] WITH CHECK ADD CONSTRAINT [FK_FILE_ASSET_uploaded_by_user_id] FOREIGN KEY ([uploaded_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[QUESTION_ATTACHMENT] WITH CHECK ADD CONSTRAINT [FK_QUESTION_ATTACHMENT_question_version_id] FOREIGN KEY ([question_version_id]) REFERENCES [dbo].[QUESTION_VERSION] ([question_version_id]);
ALTER TABLE [dbo].[QUESTION_ATTACHMENT] WITH CHECK ADD CONSTRAINT [FK_QUESTION_ATTACHMENT_question_part_id] FOREIGN KEY ([question_part_id]) REFERENCES [dbo].[QUESTION_PART] ([question_part_id]);
ALTER TABLE [dbo].[QUESTION_ATTACHMENT] WITH CHECK ADD CONSTRAINT [FK_QUESTION_ATTACHMENT_file_asset_id] FOREIGN KEY ([file_asset_id]) REFERENCES [dbo].[FILE_ASSET] ([file_asset_id]);
ALTER TABLE [dbo].[IMPORT_BATCH] WITH CHECK ADD CONSTRAINT [FK_IMPORT_BATCH_file_asset_id] FOREIGN KEY ([file_asset_id]) REFERENCES [dbo].[FILE_ASSET] ([file_asset_id]);
ALTER TABLE [dbo].[IMPORT_BATCH] WITH CHECK ADD CONSTRAINT [FK_IMPORT_BATCH_imported_by_user_id] FOREIGN KEY ([imported_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[IMPORT_ERROR] WITH CHECK ADD CONSTRAINT [FK_IMPORT_ERROR_import_batch_id] FOREIGN KEY ([import_batch_id]) REFERENCES [dbo].[IMPORT_BATCH] ([import_batch_id]);
ALTER TABLE [dbo].[WISHLIST] WITH CHECK ADD CONSTRAINT [FK_WISHLIST_owner_user_id] FOREIGN KEY ([owner_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[WISHLIST] WITH CHECK ADD CONSTRAINT [FK_WISHLIST_course_id] FOREIGN KEY ([course_id]) REFERENCES [dbo].[COURSE] ([course_id]);
ALTER TABLE [dbo].[WISHLIST] WITH CHECK ADD CONSTRAINT [FK_WISHLIST_paper_id] FOREIGN KEY ([paper_id]) REFERENCES [dbo].[PAPER] ([paper_id]);
ALTER TABLE [dbo].[WISHLIST] WITH CHECK ADD CONSTRAINT [FK_WISHLIST_deleted_by_user_id] FOREIGN KEY ([deleted_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[NOTIFICATION] WITH CHECK ADD CONSTRAINT [FK_NOTIFICATION_recipient_user_id] FOREIGN KEY ([recipient_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[NOTIFICATION] WITH CHECK ADD CONSTRAINT [FK_NOTIFICATION_paper_id] FOREIGN KEY ([paper_id]) REFERENCES [dbo].[PAPER] ([paper_id]);
ALTER TABLE [dbo].[NOTIFICATION] WITH CHECK ADD CONSTRAINT [FK_NOTIFICATION_delegation_id] FOREIGN KEY ([delegation_id]) REFERENCES [dbo].[DIRECTOR_DELEGATION] ([delegation_id]);
ALTER TABLE [dbo].[AUDIT_EVENT] WITH CHECK ADD CONSTRAINT [FK_AUDIT_EVENT_actor_user_id] FOREIGN KEY ([actor_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[AUDIT_EVENT] WITH CHECK ADD CONSTRAINT [FK_AUDIT_EVENT_delegation_id] FOREIGN KEY ([delegation_id]) REFERENCES [dbo].[DIRECTOR_DELEGATION] ([delegation_id]);
ALTER TABLE [dbo].[DATESHEET] WITH CHECK ADD CONSTRAINT [FK_DATESHEET_exam_cycle_id] FOREIGN KEY ([exam_cycle_id]) REFERENCES [dbo].[EXAM_CYCLE] ([exam_cycle_id]);
ALTER TABLE [dbo].[DATESHEET] WITH CHECK ADD CONSTRAINT [FK_DATESHEET_import_batch_id] FOREIGN KEY ([import_batch_id]) REFERENCES [dbo].[IMPORT_BATCH] ([import_batch_id]);
ALTER TABLE [dbo].[EXAM_SCHEDULE] WITH CHECK ADD CONSTRAINT [FK_EXAM_SCHEDULE_datesheet_id] FOREIGN KEY ([datesheet_id]) REFERENCES [dbo].[DATESHEET] ([datesheet_id]);
ALTER TABLE [dbo].[EXAM_SCHEDULE] WITH CHECK ADD CONSTRAINT [FK_EXAM_SCHEDULE_course_exam_id] FOREIGN KEY ([course_exam_id]) REFERENCES [dbo].[COURSE_EXAM] ([course_exam_id]);

CREATE UNIQUE INDEX [UX_PAPER_ASSIGNMENT_Current] ON [dbo].[PAPER_ASSIGNMENT] ([paper_id]) WHERE [ended_at] IS NULL;
CREATE UNIQUE INDEX [UX_TEACHING_ASSIGNMENT_Current] ON [dbo].[TEACHING_ASSIGNMENT] ([offering_section_id],[teacher_user_id]) WHERE [ends_at] IS NULL;
CREATE UNIQUE INDEX [UX_USER_ROLE_Open] ON [dbo].[USER_ROLE] ([user_id],[role_id],[department_id]) WHERE [valid_until] IS NULL;

CREATE TABLE dbo.EXAM_COMMON_TOPIC (
 common_topic_id int IDENTITY(1,1) PRIMARY KEY,
 course_exam_id int NOT NULL REFERENCES dbo.COURSE_EXAM(course_exam_id),
 topic_id int NOT NULL REFERENCES dbo.TOPIC(topic_id),
 computed_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 UNIQUE(course_exam_id, topic_id)
);
CREATE TABLE dbo.CLO_MAPPING_CHECK (
 check_id int IDENTITY(1,1) PRIMARY KEY,
 mapping_id int NOT NULL REFERENCES dbo.CLO_MAPPING(mapping_id),
 check_status nvarchar(30) NOT NULL CHECK(check_status IN ('ALIGNED','NOT_ALIGNED','NEEDS_REVIEW')),
 explanation nvarchar(max) NOT NULL,
 checker_version nvarchar(100) NOT NULL,
 checked_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE TABLE dbo.PAPER_TOPIC_CHECK (
 topic_check_id int IDENTITY(1,1) PRIMARY KEY,
 paper_version_id int NOT NULL REFERENCES dbo.PAPER_VERSION(paper_version_id),
 question_part_id int NOT NULL REFERENCES dbo.QUESTION_PART(question_part_id),
 common_topic_id int NULL REFERENCES dbo.EXAM_COMMON_TOPIC(common_topic_id),
 check_status nvarchar(20) NOT NULL CHECK(check_status IN ('ELIGIBLE','INELIGIBLE')),
 explanation nvarchar(1000) NOT NULL,
 checked_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 CHECK ((check_status='ELIGIBLE' AND common_topic_id IS NOT NULL) OR (check_status='INELIGIBLE' AND common_topic_id IS NULL))
);
ALTER TABLE dbo.QUESTION_PART ADD CONSTRAINT UQ_Part_Revision UNIQUE(question_part_id,question_version_id);
ALTER TABLE dbo.CLO_MAPPING ADD CONSTRAINT FK_Mapping_Revision FOREIGN KEY(question_version_id) REFERENCES dbo.QUESTION_VERSION(question_version_id);
ALTER TABLE dbo.CLO_MAPPING ADD CONSTRAINT FK_Mapping_Part_Revision FOREIGN KEY(question_part_id,question_version_id) REFERENCES dbo.QUESTION_PART(question_part_id,question_version_id);
ALTER TABLE dbo.CLO_MAPPING ADD CONSTRAINT FK_Mapping_ExamCLO FOREIGN KEY(exam_clo_id) REFERENCES dbo.EXAM_CLO(exam_clo_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/01_Tables.sql',2); SET NOEXEC ON; END;
GO
ALTER TABLE [dbo].[DATESHEET] WITH CHECK ADD CONSTRAINT [FK_DATESHEET_published_by_user_id]
    FOREIGN KEY ([published_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
ALTER TABLE [dbo].[EXAM_SCHEDULE] WITH CHECK ADD CONSTRAINT [FK_EXAM_SCHEDULE_DatesheetCycle]
    FOREIGN KEY ([datesheet_id], [exam_cycle_id]) REFERENCES [dbo].[DATESHEET] ([datesheet_id], [exam_cycle_id]);
ALTER TABLE [dbo].[EXAM_SCHEDULE] WITH CHECK ADD CONSTRAINT [FK_EXAM_SCHEDULE_CourseExamCycle]
    FOREIGN KEY ([course_exam_id], [exam_cycle_id]) REFERENCES [dbo].[COURSE_EXAM] ([course_exam_id], [exam_cycle_id]);
ALTER TABLE [dbo].[SYSTEM_SETTINGS] WITH CHECK ADD CONSTRAINT [FK_SYSTEM_SETTINGS_ExamCycle]
    FOREIGN KEY ([active_exam_cycle_id]) REFERENCES [dbo].[EXAM_CYCLE] ([exam_cycle_id]);
ALTER TABLE [dbo].[SYSTEM_SETTINGS] WITH CHECK ADD CONSTRAINT [FK_SYSTEM_SETTINGS_DatesheetCycle]
    FOREIGN KEY ([active_datesheet_id], [active_exam_cycle_id]) REFERENCES [dbo].[DATESHEET] ([datesheet_id], [exam_cycle_id]);
ALTER TABLE [dbo].[SYSTEM_SETTINGS] WITH CHECK ADD CONSTRAINT [FK_SYSTEM_SETTINGS_UpdatedBy]
    FOREIGN KEY ([updated_by_user_id]) REFERENCES [dbo].[APP_USER] ([user_id]);
CREATE UNIQUE INDEX [UX_DATESHEET_PublishedCycle]
    ON [dbo].[DATESHEET] ([exam_cycle_id]) WHERE [status] = N'PUBLISHED';
-- First confirmed datesheet will set the current exam. No exam is guessed here.
INSERT INTO [dbo].[SYSTEM_SETTINGS] ([settings_id]) VALUES (1);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/01_Tables.sql',3); SET NOEXEC ON; END;
GO
-- Copy the complete validated common-topic set into this table when freezing a version.
CREATE TABLE [dbo].[PAPER_VERSION_COMMON_TOPIC] (
    [paper_version_id] int NOT NULL,
    [topic_id] int NOT NULL,
    [topic_title_snapshot] nvarchar(200) NOT NULL,
    CONSTRAINT [PK_PAPER_VERSION_COMMON_TOPIC] PRIMARY KEY ([paper_version_id], [topic_id]),
    CONSTRAINT [FK_PaperVersionTopic_Version] FOREIGN KEY ([paper_version_id]) REFERENCES dbo.PAPER_VERSION(paper_version_id),
    CONSTRAINT [FK_PaperVersionTopic_Topic] FOREIGN KEY ([topic_id]) REFERENCES dbo.TOPIC(topic_id)
);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/01_Tables.sql',4); SET NOEXEC ON; END;
GO
ALTER TABLE dbo.APP_USER ADD CONSTRAINT FK_AppUser_ProfilePhoto FOREIGN KEY (profile_photo_file_asset_id) REFERENCES dbo.FILE_ASSET(file_asset_id);
ALTER TABLE dbo.TOPIC ADD CONSTRAINT FK_Topic_ParentOutline FOREIGN KEY (parent_topic_id,outline_id) REFERENCES dbo.TOPIC(topic_id,outline_id);
ALTER TABLE dbo.QUESTION_PART ADD CONSTRAINT FK_QuestionPart_ParentVersion FOREIGN KEY (parent_part_id,question_version_id) REFERENCES dbo.QUESTION_PART(question_part_id,question_version_id);
ALTER TABLE dbo.TOPIC_COVERAGE_SUBMISSION ADD CONSTRAINT FK_CoverageSubmission_Assignment FOREIGN KEY (teaching_assignment_id) REFERENCES dbo.TEACHING_ASSIGNMENT(teaching_assignment_id);
ALTER TABLE dbo.TOPIC_COVERAGE_SUBMISSION ADD CONSTRAINT FK_CoverageSubmission_Exam FOREIGN KEY (course_exam_id) REFERENCES dbo.COURSE_EXAM(course_exam_id);
ALTER TABLE dbo.TOPIC_COVERAGE_SUBMISSION ADD CONSTRAINT FK_CoverageSubmission_Submitter FOREIGN KEY (submitted_by_user_id) REFERENCES dbo.APP_USER(user_id);
ALTER TABLE dbo.TOPIC_COVERAGE ADD CONSTRAINT FK_TopicCoverage_Submission FOREIGN KEY (teaching_assignment_id,course_exam_id) REFERENCES dbo.TOPIC_COVERAGE_SUBMISSION(teaching_assignment_id,course_exam_id);
ALTER TABLE dbo.PAPER_SUBMISSION ADD CONSTRAINT UQ_Submission_Version UNIQUE(submission_id,paper_version_id);
ALTER TABLE dbo.REVIEW ADD CONSTRAINT FK_Review_SubmissionVersion FOREIGN KEY(submission_id,reviewed_version_id) REFERENCES dbo.PAPER_SUBMISSION(submission_id,paper_version_id);
ALTER TABLE dbo.QUESTION_ATTACHMENT ADD CONSTRAINT FK_Attachment_PartVersion FOREIGN KEY(question_part_id,question_version_id) REFERENCES dbo.QUESTION_PART(question_part_id,question_version_id);
ALTER TABLE dbo.COURSE_OUTLINE ADD CONSTRAINT UQ_Outline_Course UNIQUE(outline_id,course_id);
ALTER TABLE dbo.COURSE_OFFERING ADD CONSTRAINT FK_Offering_OutlineCourse FOREIGN KEY(outline_id,course_id) REFERENCES dbo.COURSE_OUTLINE(outline_id,course_id);
ALTER TABLE dbo.PAPER_VERSION ADD CONSTRAINT UQ_PaperVersion_Paper UNIQUE(paper_version_id,paper_id);
ALTER TABLE dbo.PAPER_VERSION ADD CONSTRAINT FK_PaperVersion_BasedOnPaper FOREIGN KEY(based_on_version_id,paper_id) REFERENCES dbo.PAPER_VERSION(paper_version_id,paper_id);
ALTER TABLE dbo.PAPER_VERSION ADD CONSTRAINT CK_PaperVersion_NotSelf CHECK(based_on_version_id IS NULL OR based_on_version_id <> paper_version_id);
ALTER TABLE dbo.PAPER_ITEM ADD CONSTRAINT UQ_PaperItem_Version UNIQUE(paper_item_id,paper_version_id);
ALTER TABLE dbo.COMMENT ADD CONSTRAINT FK_Comment_ItemVersion FOREIGN KEY(paper_item_id,paper_version_id) REFERENCES dbo.PAPER_ITEM(paper_item_id,paper_version_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/01_Tables.sql',5); SET NOEXEC ON; END;
GO
-- Essential lookup data, not dummy accounts.
INSERT INTO dbo.ROLE (role_code) VALUES (N'TEACHER'),(N'HOD'),(N'DIRECTOR'),(N'DATA_CELL');
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/01_Tables.sql',6); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: base/02_Views.sql
   ===================================================================== */
USE [BIIT_FYP_PaperSetting];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',7); SET NOEXEC ON; END;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',8); SET NOEXEC ON; END;
GO
-- Internal views: expose them through actor-scoped procedures, not direct client access.
CREATE VIEW dbo.vw_CurrentExam AS
SELECT ss.settings_id,ss.active_exam_cycle_id,ss.active_datesheet_id,ec.session_id,
 a.session_name,ec.exam_type,d.revision_number,d.status AS datesheet_status,ss.updated_at
FROM dbo.SYSTEM_SETTINGS ss
LEFT JOIN dbo.EXAM_CYCLE ec ON ec.exam_cycle_id=ss.active_exam_cycle_id
LEFT JOIN dbo.ACADEMIC_SESSION a ON a.session_id=ec.session_id
LEFT JOIN dbo.DATESHEET d ON d.datesheet_id=ss.active_datesheet_id;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',9); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_ActiveUserRole AS
SELECT ur.user_role_id,ur.user_id,r.role_code,ur.department_id
FROM dbo.USER_ROLE ur JOIN dbo.ROLE r ON r.role_id=ur.role_id
JOIN dbo.APP_USER u ON u.user_id=ur.user_id
WHERE u.is_active=1 AND ur.valid_from<=SYSUTCDATETIME()
AND (ur.valid_until IS NULL OR ur.valid_until>SYSUTCDATETIME());
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',10); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_CourseExam AS
SELECT ce.course_exam_id,ce.offering_id,ce.exam_cycle_id,ce.required_marks,ce.duration_minutes,
 ce.scope_locked_at,o.course_id,o.outline_id,o.lead_department_id,ec.session_id,
 c.course_code,c.course_title,a.session_name,ec.exam_type
FROM dbo.COURSE_EXAM ce JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id
JOIN dbo.COURSE c ON c.course_id=o.course_id
JOIN dbo.EXAM_CYCLE ec ON ec.exam_cycle_id=ce.exam_cycle_id
JOIN dbo.ACADEMIC_SESSION a ON a.session_id=ec.session_id;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',11); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_RequiredCoverage AS
SELECT ce.course_exam_id,ta.teaching_assignment_id,ta.teacher_user_id,os.section_id,
 s.section_name,u.full_name,cs.coverage_submission_id,
 COALESCE(cs.submission_status,N'DRAFT') AS submission_status,cs.submitted_at
FROM dbo.COURSE_EXAM ce
JOIN dbo.OFFERING_SECTION os ON os.offering_id=ce.offering_id
JOIN dbo.SECTION s ON s.section_id=os.section_id
JOIN dbo.TEACHING_ASSIGNMENT ta ON ta.offering_section_id=os.offering_section_id
JOIN dbo.APP_USER u ON u.user_id=ta.teacher_user_id
LEFT JOIN dbo.TOPIC_COVERAGE_SUBMISSION cs ON cs.teaching_assignment_id=ta.teaching_assignment_id AND cs.course_exam_id=ce.course_exam_id
WHERE ta.starts_at<=SYSUTCDATETIME() AND (ta.ends_at IS NULL OR ta.ends_at>SYSUTCDATETIME());
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',12); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_ComputedCommonTopic AS
SELECT ce.course_exam_id,t.topic_id,t.topic_title
FROM dbo.vw_CourseExam ce JOIN dbo.TOPIC t ON t.outline_id=ce.outline_id
WHERE EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage r WHERE r.course_exam_id=ce.course_exam_id)
AND NOT EXISTS(SELECT 1 FROM dbo.OFFERING_SECTION os WHERE os.offering_id=ce.offering_id
 AND NOT EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage r WHERE r.course_exam_id=ce.course_exam_id AND r.section_id=os.section_id))
AND NOT EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage r WHERE r.course_exam_id=ce.course_exam_id
 AND (r.submission_status<>N'SUBMITTED' OR NOT EXISTS(
 SELECT 1 FROM dbo.TOPIC_COVERAGE tc WHERE tc.course_exam_id=ce.course_exam_id
 AND tc.teaching_assignment_id=r.teaching_assignment_id AND tc.topic_id=t.topic_id AND tc.coverage_status=N'COVERED')));
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',13); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_PaperVersionSummary AS
SELECT v.paper_version_id,v.paper_id,v.revision_number,v.frozen_at,v.required_marks_snapshot,
 v.duration_minutes_snapshot,v.row_version,
 (SELECT COUNT(*) FROM dbo.PAPER_ITEM i WHERE i.paper_version_id=v.paper_version_id AND i.placement=N'MAIN') AS main_question_count,
 COALESCE((SELECT SUM(qp.marks) FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id
 WHERE i.paper_version_id=v.paper_version_id AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM'),0) AS added_marks
FROM dbo.PAPER_VERSION v;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',14); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_LatestCLOCheck AS
SELECT c.check_id,c.mapping_id,c.check_status,c.explanation,c.checker_version,c.checked_at
FROM dbo.CLO_MAPPING_CHECK c
WHERE NOT EXISTS(SELECT 1 FROM dbo.CLO_MAPPING_CHECK n WHERE n.mapping_id=c.mapping_id AND n.check_id>c.check_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',15); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_PaperList AS
SELECT p.paper_id,p.course_exam_id,p.workflow_status,p.archived_at,p.deleted_at,
 ce.course_code,ce.course_title,ce.session_name,ce.exam_type,ce.exam_cycle_id,ce.lead_department_id,
 pa.setter_user_id,u.full_name AS setter_name,pa.due_at,v.paper_version_id,v.revision_number,v.frozen_at
FROM dbo.PAPER p JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=p.course_exam_id
LEFT JOIN dbo.PAPER_ASSIGNMENT pa ON pa.paper_id=p.paper_id AND pa.ended_at IS NULL
LEFT JOIN dbo.APP_USER u ON u.user_id=pa.setter_user_id
OUTER APPLY(SELECT TOP(1) pv.paper_version_id,pv.revision_number,pv.frozen_at FROM dbo.PAPER_VERSION pv
 WHERE pv.paper_id=p.paper_id ORDER BY pv.revision_number DESC) v;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',16); SET NOEXEC ON; END;
GO
CREATE VIEW dbo.vw_DatesheetHistory AS
SELECT d.datesheet_id,d.exam_cycle_id,a.session_name,ec.exam_type,d.revision_number,
 d.status,d.published_at,d.published_by_user_id,
 CONVERT(bit,CASE WHEN ss.active_datesheet_id=d.datesheet_id THEN 1 ELSE 0 END) AS is_current
FROM dbo.DATESHEET d JOIN dbo.EXAM_CYCLE ec ON ec.exam_cycle_id=d.exam_cycle_id
JOIN dbo.ACADEMIC_SESSION a ON a.session_id=ec.session_id CROSS JOIN dbo.SYSTEM_SETTINGS ss;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/02_Views.sql',17); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: base/03_Functions.sql
   ===================================================================== */
USE [BIIT_FYP_PaperSetting];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/03_Functions.sql',18); SET NOEXEC ON; END;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/03_Functions.sql',19); SET NOEXEC ON; END;
GO
CREATE OR ALTER FUNCTION dbo.fn_CanAccessExam(@ActorId int,@ExamId int)
RETURNS bit AS
BEGIN
 DECLARE @Allowed bit=0;
 SELECT @Allowed=1 FROM dbo.vw_CourseExam ce WHERE ce.course_exam_id=@ExamId
 AND (EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole r WHERE r.user_id=@ActorId AND
 (r.role_code IN(N'DIRECTOR',N'DATA_CELL') OR (r.role_code=N'HOD' AND (r.department_id IS NULL OR r.department_id=ce.lead_department_id))))
 OR EXISTS(SELECT 1 FROM dbo.TEACHING_ASSIGNMENT ta JOIN dbo.OFFERING_SECTION os ON os.offering_section_id=ta.offering_section_id JOIN dbo.vw_ActiveUserRole r ON r.user_id=ta.teacher_user_id AND r.role_code=N'TEACHER'
 WHERE os.offering_id=ce.offering_id AND ta.teacher_user_id=@ActorId AND ta.starts_at<=SYSUTCDATETIME())
 OR EXISTS(SELECT 1 FROM dbo.DIRECTOR_DELEGATION dd JOIN dbo.vw_ActiveUserRole gr ON gr.user_role_id=dd.grantor_user_role_id AND gr.role_code=N'DIRECTOR'
 JOIN dbo.APP_USER u ON u.user_id=dd.delegate_user_id AND u.is_active=1
 WHERE dd.delegate_user_id=@ActorId AND dd.revoked_at IS NULL AND dd.starts_at<=SYSUTCDATETIME() AND dd.ends_at>SYSUTCDATETIME()));
 RETURN @Allowed;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/03_Functions.sql',20); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: base/04_Procedures.sql
   ===================================================================== */
USE [BIIT_FYP_PaperSetting];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',21); SET NOEXEC ON; END;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',22); SET NOEXEC ON; END;
GO
-- Internal authorization helper. ActorId must come from the authenticated API identity.
CREATE OR ALTER PROCEDURE dbo.usp_RequireRole
@ActorId int, @RoleCode nvarchar(40), @DepartmentId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=@RoleCode
 AND (@DepartmentId IS NULL OR department_id=@DepartmentId OR department_id IS NULL))
 THROW 51001, 'This action is not allowed for your active role/department.', 1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',23); SET NOEXEC ON; END;
GO
-- Internal helper: verifies the actor can see this course/exam.
CREATE OR ALTER PROCEDURE dbo.usp_RequireExamAccess
@ActorId int, @ExamId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF dbo.fn_CanAccessExam(@ActorId,@ExamId)=0 THROW 51002, 'Course/exam access denied.', 1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',24); SET NOEXEC ON; END;
GO
-- Internal helper: locks a draft and checks setter ownership plus optimistic concurrency.
CREATE OR ALTER PROCEDURE dbo.usp_RequireDraftSetter
@ActorId int, @VersionId int, @ExpectedRowVersion binary(8)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @PaperId int,@Frozen datetime2(0),@Actual binary(8);
SELECT @PaperId=paper_id,@Frozen=frozen_at,@Actual=row_version FROM dbo.PAPER_VERSION WITH(UPDLOCK,HOLDLOCK) WHERE paper_version_id=@VersionId;
IF @PaperId IS NULL OR @Frozen IS NOT NULL THROW 51003, 'Version missing or frozen; create a new revision.', 1;
IF @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51004, 'Workspace changed. Reload and retry.', 1;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL)
 THROW 51005, 'Only the assigned setter can finalize or reorganize the draft.', 1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@VersionId)
 THROW 51006, 'Only the latest draft may be edited.', 1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',25); SET NOEXEC ON; END;
GO
-- Returns the global default session/exam; NULL IDs mean Data Cell has not published a datesheet.
CREATE OR ALTER PROCEDURE dbo.usp_GetCurrentExam
@ActorId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId) THROW 51001,'Active role required.',1;
SELECT * FROM dbo.vw_CurrentExam;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',26); SET NOEXEC ON; END;
GO
-- Returns the signed-in user profile and active roles; never returns password_hash.
CREATE OR ALTER PROCEDURE dbo.usp_GetProfile
@ActorId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SELECT user_id,staff_number,full_name,email,phone_number,designation,profile_photo_file_asset_id,home_department_id,is_active FROM dbo.APP_USER WHERE user_id=@ActorId AND is_active=1;
SELECT user_role_id,role_code,department_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',27); SET NOEXEC ON; END;
GO
-- Updates personal profile. Email, designation and role changes are administrative operations.
CREATE OR ALTER PROCEDURE dbo.usp_UpdateProfile
@ActorId int,@FullName nvarchar(200),@Phone nvarchar(30)=NULL,@PhotoFileId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
IF NULLIF(LTRIM(RTRIM(@FullName)),N'') IS NULL THROW 51010,'Name is required.',1;
IF @PhotoFileId IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.FILE_ASSET WHERE file_asset_id=@PhotoFileId AND uploaded_by_user_id=@ActorId AND mime_type LIKE N'image/%') THROW 51010,'Invalid profile image.',1;
UPDATE dbo.APP_USER SET full_name=@FullName,phone_number=@Phone,profile_photo_file_asset_id=@PhotoFileId WHERE user_id=@ActorId AND is_active=1;
IF @@ROWCOUNT=0 THROW 51010,'Active user not found.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',28); SET NOEXEC ON; END;
GO
-- Trusted authentication service ONLY: verify password in ASP.NET; never expose this result to the client.
CREATE OR ALTER PROCEDURE dbo.usp_GetLoginRecord
@Email nvarchar(256)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SELECT user_id,password_hash,is_active FROM dbo.APP_USER WHERE email=@Email;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',29); SET NOEXEC ON; END;
GO
-- API must verify current password/reset token before calling; SQL never hashes plaintext passwords.
CREATE OR ALTER PROCEDURE dbo.usp_ChangePasswordHash
@ActorId int,@NewPasswordHash nvarchar(256)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
IF LEN(@NewPasswordHash)<30 THROW 51010,'Pass a password hash produced by the API password hasher.',1;
UPDATE dbo.APP_USER SET password_hash=@NewPasswordHash WHERE user_id=@ActorId AND is_active=1;
IF @@ROWCOUNT=0 THROW 51010,'Active user not found.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',30); SET NOEXEC ON; END;
GO
-- Records a file already uploaded/validated by the API; bytes stay in file storage.
CREATE OR ALTER PROCEDURE dbo.usp_RegisterFile
@ActorId int,@StorageKey nvarchar(256),@OriginalName nvarchar(256),@MimeType nvarchar(128),@Checksum nvarchar(256)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId) THROW 51001,'Active user role required.',1;
INSERT dbo.FILE_ASSET(uploaded_by_user_id,storage_key,original_name,mime_type,checksum,created_at)
OUTPUT inserted.file_asset_id VALUES(@ActorId,@StorageKey,@OriginalName,@MimeType,@Checksum,SYSUTCDATETIME());
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',31); SET NOEXEC ON; END;
GO
-- Data Cell creates department. Duplicate natural keys are rejected by table constraints.
CREATE OR ALTER PROCEDURE dbo.usp_AddDepartment
@ActorId int,@department_code nvarchar(40),@department_name nvarchar(200)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
INSERT dbo.DEPARTMENT(department_code,department_name) OUTPUT inserted.department_id VALUES(@department_code,@department_name);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',32); SET NOEXEC ON; END;
GO
-- Data Cell creates program. Duplicate natural keys are rejected by table constraints.
CREATE OR ALTER PROCEDURE dbo.usp_AddProgram
@ActorId int,@department_id int,@program_code nvarchar(40),@program_name nvarchar(200)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
INSERT dbo.PROGRAM(department_id,program_code,program_name) OUTPUT inserted.program_id VALUES(@department_id,@program_code,@program_name);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',33); SET NOEXEC ON; END;
GO
-- Data Cell creates session. Duplicate natural keys are rejected by table constraints.
CREATE OR ALTER PROCEDURE dbo.usp_AddSession
@ActorId int,@session_name nvarchar(200),@starts_on date,@ends_on date
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
INSERT dbo.ACADEMIC_SESSION(session_name,starts_on,ends_on) OUTPUT inserted.session_id VALUES(@session_name,@starts_on,@ends_on);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',34); SET NOEXEC ON; END;
GO
-- Data Cell creates section. Duplicate natural keys are rejected by table constraints.
CREATE OR ALTER PROCEDURE dbo.usp_AddSection
@ActorId int,@program_id int,@session_id int,@section_name nvarchar(200),@semester_number int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
INSERT dbo.SECTION(program_id,session_id,section_name,semester_number) OUTPUT inserted.section_id VALUES(@program_id,@session_id,@section_name,@semester_number);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',35); SET NOEXEC ON; END;
GO
-- Data Cell creates course. Duplicate natural keys are rejected by table constraints.
CREATE OR ALTER PROCEDURE dbo.usp_AddCourse
@ActorId int,@owner_department_id int,@course_code nvarchar(40),@course_title nvarchar(200)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
INSERT dbo.COURSE(owner_department_id,course_code,course_title) OUTPUT inserted.course_id VALUES(@owner_department_id,@course_code,@course_title);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',36); SET NOEXEC ON; END;
GO
-- Data Cell creates examcycle. Duplicate natural keys are rejected by table constraints.
CREATE OR ALTER PROCEDURE dbo.usp_AddExamCycle
@ActorId int,@session_id int,@exam_type nvarchar(40)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
INSERT dbo.EXAM_CYCLE(session_id,exam_type) OUTPUT inserted.exam_cycle_id VALUES(@session_id,@exam_type);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',37); SET NOEXEC ON; END;
GO
-- Data Cell imports a staff account. Role assignment is a separate Director-authorized operation.
CREATE OR ALTER PROCEDURE dbo.usp_CreateUser
@ActorId int,@StaffNumber nvarchar(200),@FullName nvarchar(200),@Email nvarchar(256),@PasswordHash nvarchar(256),@DepartmentId int,@Designation nvarchar(100)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF LEN(@PasswordHash)<30 THROW 51010,'API-generated password hash is required.',1;
INSERT dbo.APP_USER(staff_number,full_name,email,password_hash,home_department_id,designation)
OUTPUT inserted.user_id VALUES(@StaffNumber,@FullName,@Email,@PasswordHash,@DepartmentId,@Designation);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',38); SET NOEXEC ON; END;
GO
-- Director grants a staff role. Bootstrap first Director manually once; there is no Student role.
CREATE OR ALTER PROCEDURE dbo.usp_GrantUserRole
@ActorId int,@UserId int,@RoleCode nvarchar(40),@DepartmentId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
DECLARE @RoleId int=(SELECT role_id FROM dbo.ROLE WHERE role_code=@RoleCode);
IF @RoleId IS NULL THROW 51010,'Unknown role.',1;
INSERT dbo.USER_ROLE(user_id,role_id,department_id,valid_from) OUTPUT inserted.user_role_id VALUES(@UserId,@RoleId,@DepartmentId,DATEADD(second,DATEDIFF(second,'20000101',SYSUTCDATETIME()),CONVERT(datetime2(0),'20000101')));
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',39); SET NOEXEC ON; END;
GO
-- Ends another staff role without deleting its history.
CREATE OR ALTER PROCEDURE dbo.usp_EndUserRole
@ActorId int,@UserRoleId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
IF EXISTS(SELECT 1 FROM dbo.USER_ROLE WHERE user_role_id=@UserRoleId AND user_id=@ActorId) THROW 51010,'Do not revoke your own role through this action.',1;
UPDATE dbo.USER_ROLE SET valid_until=SYSUTCDATETIME() WHERE user_role_id=@UserRoleId AND valid_until IS NULL AND valid_from<SYSUTCDATETIME();
IF @@ROWCOUNT=0 THROW 51010,'Role not found, already ended or too new to end in the same second.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',40); SET NOEXEC ON; END;
GO
-- HOD creates an unpublished outline. A published outline is treated as immutable.
CREATE OR ALTER PROCEDURE dbo.usp_CreateOutline
@ActorId int,@CourseId int,@VersionNumber int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int=(SELECT owner_department_id FROM dbo.COURSE WHERE course_id=@CourseId);
IF @Dept IS NULL THROW 51010,'Course not found.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
INSERT dbo.COURSE_OUTLINE(course_id,version_number) OUTPUT inserted.outline_id VALUES(@CourseId,@VersionNumber);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',41); SET NOEXEC ON; END;
GO
-- Adds a topic/subtopic to a draft outline. New child IDs prevent ancestor cycles.
CREATE OR ALTER PROCEDURE dbo.usp_AddOutlineTopic
@ActorId int,@OutlineId int,@Title nvarchar(200),@ParentTopicId int=NULL,@Week int=NULL,@SortOrder int=1
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE o.outline_id=@OutlineId AND o.published_at IS NULL;
IF @Dept IS NULL THROW 51010,'Outline missing or already published.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
INSERT dbo.TOPIC(outline_id,topic_title,parent_topic_id,week_number,sort_order) OUTPUT inserted.topic_id VALUES(@OutlineId,@Title,@ParentTopicId,@Week,@SortOrder);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',42); SET NOEXEC ON; END;
GO
-- Adds a course-specific CLO statement; no CLO marks/weight fields.
CREATE OR ALTER PROCEDURE dbo.usp_AddOutlineCLO
@ActorId int,@OutlineId int,@Code nvarchar(40),@Statement nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE o.outline_id=@OutlineId AND o.published_at IS NULL;
IF @Dept IS NULL THROW 51010,'Outline missing or published.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
INSERT dbo.CLO(outline_id,clo_code,clo_statement) OUTPUT inserted.clo_id VALUES(@OutlineId,@Code,@Statement);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',43); SET NOEXEC ON; END;
GO
-- Publishes an outline; later curriculum changes require a new outline version.
CREATE OR ALTER PROCEDURE dbo.usp_PublishOutline
@ActorId int,@OutlineId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE o.outline_id=@OutlineId AND o.published_at IS NULL;
IF @Dept IS NULL THROW 51010,'Draft outline not found.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF NOT EXISTS(SELECT 1 FROM dbo.TOPIC WHERE outline_id=@OutlineId) OR NOT EXISTS(SELECT 1 FROM dbo.CLO WHERE outline_id=@OutlineId) THROW 51010,'Add topics and CLOs first.',1;
UPDATE dbo.COURSE_OUTLINE SET published_at=SYSUTCDATETIME() WHERE outline_id=@OutlineId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',44); SET NOEXEC ON; END;
GO
-- Creates a course offering for a session using a published course outline.
CREATE OR ALTER PROCEDURE dbo.usp_AddCourseOffering
@ActorId int,@CourseId int,@OutlineId int,@SessionId int,@DepartmentId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_OUTLINE WHERE outline_id=@OutlineId AND course_id=@CourseId AND published_at IS NOT NULL) THROW 51010,'Use a published outline for this course.',1;
INSERT dbo.COURSE_OFFERING(course_id,outline_id,session_id,lead_department_id) OUTPUT inserted.offering_id VALUES(@CourseId,@OutlineId,@SessionId,@DepartmentId);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',45); SET NOEXEC ON; END;
GO
-- Connects a section to its course; cannot expand teaching scope after common topics are locked.
CREATE OR ALTER PROCEDURE dbo.usp_AddOfferingSection
@ActorId int,@OfferingId int,@SectionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_OFFERING o JOIN dbo.SECTION s ON s.session_id=o.session_id WHERE o.offering_id=@OfferingId AND s.section_id=@SectionId) THROW 51010,'Section and offering must share the session.',1;
IF EXISTS(SELECT 1 FROM dbo.COURSE_EXAM WITH(UPDLOCK,HOLDLOCK) WHERE offering_id=@OfferingId AND scope_locked_at IS NOT NULL) THROW 51010,'Teaching scope is locked for this offering.',1;
INSERT dbo.OFFERING_SECTION(offering_id,section_id) OUTPUT inserted.offering_section_id VALUES(@OfferingId,@SectionId);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',46); SET NOEXEC ON; END;
GO
-- Data Cell records which teacher teaches which section. Paper setter assignment remains HOD-only.
CREATE OR ALTER PROCEDURE dbo.usp_AssignTeaching
@ActorId int,@OfferingSectionId int,@TeacherId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
EXEC dbo.usp_RequireRole @TeacherId,N'TEACHER';
IF EXISTS(SELECT 1 FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.OFFERING_SECTION os ON os.offering_id=ce.offering_id WHERE os.offering_section_id=@OfferingSectionId AND ce.scope_locked_at IS NOT NULL) THROW 51010,'Teaching scope is locked.',1;
INSERT dbo.TEACHING_ASSIGNMENT(offering_section_id,teacher_user_id,starts_at) OUTPUT inserted.teaching_assignment_id VALUES(@OfferingSectionId,@TeacherId,DATEADD(second,DATEDIFF(second,'20000101',SYSUTCDATETIME()),CONVERT(datetime2(0),'20000101')));
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',47); SET NOEXEC ON; END;
GO
-- HOD defines course exam marks/duration; these are snapshotted into each paper version.
CREATE OR ALTER PROCEDURE dbo.usp_ConfigureCourseExam
@ActorId int,@OfferingId int,@ExamCycleId int,@Marks decimal(10,2),@Duration int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int=(SELECT lead_department_id FROM dbo.COURSE_OFFERING WHERE offering_id=@OfferingId);
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_OFFERING o JOIN dbo.EXAM_CYCLE ec ON ec.session_id=o.session_id WHERE o.offering_id=@OfferingId AND ec.exam_cycle_id=@ExamCycleId) THROW 51010,'Offering/exam session mismatch.',1;
INSERT dbo.COURSE_EXAM(offering_id,exam_cycle_id,required_marks,duration_minutes,configured_by_user_id)
OUTPUT inserted.course_exam_id VALUES(@OfferingId,@ExamCycleId,@Marks,@Duration,@ActorId);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',48); SET NOEXEC ON; END;
GO
-- Sets eligible CLOs per course exam, e.g. [1,2,3]. CLO-1 of another course is not interchangeable.
CREATE OR ALTER PROCEDURE dbo.usp_SetExamCLOs
@ActorId int,@ExamId int,@CloIdsJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int,@Outline int,@Locked datetime2(0);
SELECT @Dept=o.lead_department_id,@Outline=o.outline_id,@Locked=ce.scope_locked_at FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE ce.course_exam_id=@ExamId;
IF @Outline IS NULL OR @Locked IS NOT NULL THROW 51010,'Exam missing or scope locked.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF ISJSON(@CloIdsJson)<>1 THROW 51010,'CLO IDs must be a JSON array.',1;
DECLARE @Ids TABLE(id int PRIMARY KEY);
INSERT @Ids SELECT CONVERT(int,value) FROM OPENJSON(@CloIdsJson);
IF NOT EXISTS(SELECT 1 FROM @Ids) OR EXISTS(SELECT 1 FROM @Ids i WHERE NOT EXISTS(SELECT 1 FROM dbo.CLO WHERE clo_id=i.id AND outline_id=@Outline)) THROW 51010,'Choose CLOs belonging to this course outline.',1;
DELETE dbo.EXAM_CLO WHERE course_exam_id=@ExamId AND clo_id NOT IN(SELECT id FROM @Ids);
INSERT dbo.EXAM_CLO(course_exam_id,clo_id) SELECT @ExamId,id FROM @Ids i WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE course_exam_id=@ExamId AND clo_id=i.id);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',49); SET NOEXEC ON; END;
GO
-- Teacher saves the complete selection for ONE assigned section; [] with Submit=1 means explicitly no topics covered.
CREATE OR ALTER PROCEDURE dbo.usp_SaveCoverage
@ActorId int,@ExamId int,@TeachingAssignmentId int,@TopicsJson nvarchar(max),@Submit bit=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Locked datetime2(0),@Outline int;
SELECT @Locked=ce.scope_locked_at,@Outline=o.outline_id FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE ce.course_exam_id=@ExamId;
IF @Outline IS NULL OR @Locked IS NOT NULL THROW 51020,'Exam missing or topic scope already locked.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId AND teaching_assignment_id=@TeachingAssignmentId AND teacher_user_id=@ActorId) THROW 51020,'This section is not assigned to you.',1;
IF ISJSON(@TopicsJson)<>1 THROW 51020,'Supply topics as JSON.',1;
DECLARE @Topics TABLE(topic_id int PRIMARY KEY,status nvarchar(40) NOT NULL);
INSERT @Topics SELECT topic_id,status FROM OPENJSON(@TopicsJson) WITH(topic_id int,status nvarchar(40));
IF EXISTS(SELECT 1 FROM @Topics t WHERE status NOT IN(N'COVERED',N'IN_PROGRESS',N'NOT_STARTED') OR NOT EXISTS(SELECT 1 FROM dbo.TOPIC WHERE topic_id=t.topic_id AND outline_id=@Outline)) THROW 51020,'Invalid topic/status for this course.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.TOPIC_COVERAGE_SUBMISSION WHERE teaching_assignment_id=@TeachingAssignmentId AND course_exam_id=@ExamId)
 INSERT dbo.TOPIC_COVERAGE_SUBMISSION(teaching_assignment_id,course_exam_id) VALUES(@TeachingAssignmentId,@ExamId);
UPDATE dbo.TOPIC_COVERAGE_SUBMISSION SET submission_status=CASE WHEN @Submit=1 THEN N'SUBMITTED' ELSE N'DRAFT' END,
 submitted_by_user_id=CASE WHEN @Submit=1 THEN @ActorId END,submitted_at=CASE WHEN @Submit=1 THEN SYSUTCDATETIME() END
WHERE teaching_assignment_id=@TeachingAssignmentId AND course_exam_id=@ExamId;
DELETE dbo.TOPIC_COVERAGE WHERE teaching_assignment_id=@TeachingAssignmentId AND course_exam_id=@ExamId;
INSERT dbo.TOPIC_COVERAGE(teaching_assignment_id,course_exam_id,topic_id,coverage_status) SELECT @TeachingAssignmentId,@ExamId,topic_id,status FROM @Topics;
SELECT * FROM dbo.vw_RequiredCoverage WHERE teaching_assignment_id=@TeachingAssignmentId AND course_exam_id=@ExamId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',50); SET NOEXEC ON; END;
GO
-- Four result sets: teacher/section submissions, topic matrix, common topics, eligible CLOs.
CREATE OR ALTER PROCEDURE dbo.usp_GetTopicCoverage
@ActorId int,@ExamId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
SELECT * FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId;
SELECT t.topic_id,t.parent_topic_id,t.topic_title,t.sort_order,r.teaching_assignment_id,r.section_name,r.full_name,
 COALESCE(tc.coverage_status,N'NOT_STARTED') AS coverage_status,r.submission_status
FROM dbo.vw_CourseExam ce JOIN dbo.TOPIC t ON t.outline_id=ce.outline_id JOIN dbo.vw_RequiredCoverage r ON r.course_exam_id=ce.course_exam_id
LEFT JOIN dbo.TOPIC_COVERAGE tc ON tc.course_exam_id=ce.course_exam_id AND tc.teaching_assignment_id=r.teaching_assignment_id AND tc.topic_id=t.topic_id
WHERE ce.course_exam_id=@ExamId ORDER BY t.sort_order,t.topic_id,r.section_name;
SELECT * FROM dbo.vw_ComputedCommonTopic WHERE course_exam_id=@ExamId;
SELECT ec.exam_clo_id,c.clo_code,c.clo_statement FROM dbo.EXAM_CLO ec JOIN dbo.CLO c ON c.clo_id=ec.clo_id WHERE ec.course_exam_id=@ExamId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',51); SET NOEXEC ON; END;
GO
-- HOD locks the common-topic intersection after every required section submits. Coverage cannot then change silently.
CREATE OR ALTER PROCEDURE dbo.usp_LockCommonTopics
@ActorId int,@ExamId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int,@Locked datetime2(0);
SELECT @Dept=o.lead_department_id,@Locked=ce.scope_locked_at FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE ce.course_exam_id=@ExamId;
IF @Dept IS NULL OR @Locked IS NOT NULL THROW 51020,'Exam missing or already locked.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF NOT EXISTS(SELECT 1 FROM dbo.vw_ComputedCommonTopic WHERE course_exam_id=@ExamId) THROW 51020,'All sections must submit and have at least one common topic.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE course_exam_id=@ExamId) THROW 51020,'Configure exam CLOs first.',1;
INSERT dbo.EXAM_COMMON_TOPIC(course_exam_id,topic_id) SELECT course_exam_id,topic_id FROM dbo.vw_ComputedCommonTopic WHERE course_exam_id=@ExamId;
UPDATE dbo.COURSE_EXAM SET scope_locked_at=SYSUTCDATETIME() WHERE course_exam_id=@ExamId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',52); SET NOEXEC ON; END;
GO
-- Creates a validated preview revision. Does NOT change current exam. Correct a preview by creating a new draft.
CREATE OR ALTER PROCEDURE dbo.usp_SaveDatesheetDraft
@ActorId int,@ExamCycleId int,@ScheduleJson nvarchar(max),@ImportBatchId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
DECLARE @Revision int,@DatesheetId int,@Cycle int;
SELECT @Cycle=exam_cycle_id FROM dbo.EXAM_CYCLE WITH(UPDLOCK,HOLDLOCK) WHERE exam_cycle_id=@ExamCycleId;
IF @Cycle IS NULL THROW 51021,'Exam cycle does not exist.',1;
IF ISJSON(@ScheduleJson)<>1 THROW 51021,'Schedule JSON is invalid.',1;
DECLARE @Schedule TABLE(course_exam_id int PRIMARY KEY,exam_date date NOT NULL,start_time time(0) NOT NULL,end_time time(0) NOT NULL);
INSERT @Schedule SELECT course_exam_id,exam_date,start_time,end_time FROM OPENJSON(@ScheduleJson) WITH(course_exam_id int,exam_date date,start_time time(0),end_time time(0));
IF NOT EXISTS(SELECT 1 FROM @Schedule) OR EXISTS(SELECT 1 FROM @Schedule s WHERE end_time<=start_time OR NOT EXISTS(SELECT 1 FROM dbo.COURSE_EXAM WHERE course_exam_id=s.course_exam_id AND exam_cycle_id=@ExamCycleId)) THROW 51021,'Empty schedule, invalid times or course/exam mismatch.',1;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.DATESHEET WHERE exam_cycle_id=@ExamCycleId;
INSERT dbo.DATESHEET(exam_cycle_id,import_batch_id,revision_number) VALUES(@ExamCycleId,@ImportBatchId,@Revision);
SET @DatesheetId=CONVERT(int,SCOPE_IDENTITY());
INSERT dbo.EXAM_SCHEDULE(datesheet_id,course_exam_id,exam_cycle_id,exam_date,start_time,end_time)
SELECT @DatesheetId,course_exam_id,@ExamCycleId,exam_date,start_time,end_time FROM @Schedule;
SELECT @DatesheetId AS datesheet_id,@Revision AS revision_number,N'DRAFT' AS status;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',53); SET NOEXEC ON; END;
GO
-- Returns preview header, schedule rows and missing-course errors before confirmation.
CREATE OR ALTER PROCEDURE dbo.usp_GetDatesheetPreview
@ActorId int,@DatesheetId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
SELECT * FROM dbo.vw_DatesheetHistory WHERE datesheet_id=@DatesheetId;
SELECT s.schedule_id,ce.course_code,ce.course_title,s.exam_date,s.start_time,s.end_time FROM dbo.EXAM_SCHEDULE s JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=s.course_exam_id WHERE s.datesheet_id=@DatesheetId ORDER BY s.exam_date,s.start_time,ce.course_code;
SELECT ce.course_exam_id,ce.course_code,N'MISSING_SCHEDULE' AS validation_error FROM dbo.vw_CourseExam ce JOIN dbo.DATESHEET d ON d.exam_cycle_id=ce.exam_cycle_id WHERE d.datesheet_id=@DatesheetId AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE s WHERE s.datesheet_id=d.datesheet_id AND s.course_exam_id=ce.course_exam_id);
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',54); SET NOEXEC ON; END;
GO
-- Confirm & Set Current: publishes, supersedes the old same-cycle revision, updates defaults and audits atomically.
CREATE OR ALTER PROCEDURE dbo.usp_PublishDatesheet
@ActorId int,@DatesheetId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
DECLARE @Cycle int,@Previous int,@Status nvarchar(20);
SELECT @Previous=active_datesheet_id FROM dbo.SYSTEM_SETTINGS WITH(UPDLOCK,HOLDLOCK) WHERE settings_id=1;
SELECT @Cycle=exam_cycle_id,@Status=status FROM dbo.DATESHEET WITH(UPDLOCK,HOLDLOCK) WHERE datesheet_id=@DatesheetId;
IF @Cycle IS NULL OR @Status<>N'DRAFT' THROW 51021,'Select an unpublished draft.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE WHERE datesheet_id=@DatesheetId) OR EXISTS(SELECT 1 FROM dbo.COURSE_EXAM ce WHERE ce.exam_cycle_id=@Cycle AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE s WHERE s.datesheet_id=@DatesheetId AND s.course_exam_id=ce.course_exam_id)) THROW 51021,'All configured courses must have valid schedule entries.',1;
UPDATE dbo.DATESHEET SET status=N'SUPERSEDED' WHERE exam_cycle_id=@Cycle AND status=N'PUBLISHED';
UPDATE dbo.DATESHEET SET status=N'PUBLISHED',published_by_user_id=@ActorId,published_at=SYSUTCDATETIME() WHERE datesheet_id=@DatesheetId;
UPDATE dbo.SYSTEM_SETTINGS SET active_exam_cycle_id=@Cycle,active_datesheet_id=@DatesheetId,updated_by_user_id=@ActorId,updated_at=SYSUTCDATETIME() WHERE settings_id=1;
INSERT dbo.AUDIT_EVENT(actor_user_id,entity_type,entity_key,action,after_data,occurred_at)
VALUES(@ActorId,N'DATESHEET',CONVERT(nvarchar(200),@DatesheetId),N'PUBLISH_AND_SET_CURRENT',(SELECT @Cycle AS exam_cycle_id,@Previous AS previous_datesheet_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());
SELECT * FROM dbo.vw_CurrentExam;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',55); SET NOEXEC ON; END;
GO
-- Data Cell sees draft, published, superseded revisions and the global current marker.
CREATE OR ALTER PROCEDURE dbo.usp_GetDatesheetHistory
@ActorId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
SELECT * FROM dbo.vw_DatesheetHistory ORDER BY datesheet_id DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',56); SET NOEXEC ON; END;
GO
-- HOD assigns/reassigns one setter. Other course teachers are registered as contributors.
CREATE OR ALTER PROCEDURE dbo.usp_AssignPaperSetter
@ActorId int,@ExamId int,@TeacherId int,@DueAt datetime2(0)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int,@PaperId int,@Locked datetime2(0);
SELECT @Dept=o.lead_department_id,@Locked=ce.scope_locked_at FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE ce.course_exam_id=@ExamId;
IF @Dept IS NULL THROW 51030,'Exam missing.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
EXEC dbo.usp_RequireRole @TeacherId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId AND teacher_user_id=@TeacherId) THROW 51030,'Setter must teach this course.',1;
SELECT @PaperId=paper_id FROM dbo.PAPER WITH(UPDLOCK,HOLDLOCK) WHERE course_exam_id=@ExamId;
IF @PaperId IS NULL BEGIN
 INSERT dbo.PAPER(course_exam_id,workflow_status) VALUES(@ExamId,N'ASSIGNED'); SET @PaperId=CONVERT(int,SCOPE_IDENTITY());
END;
IF EXISTS(SELECT 1 FROM dbo.PAPER WHERE paper_id=@PaperId AND workflow_status IN(N'SUBMITTED',N'HOD_REVIEWED',N'APPROVED',N'RECEIVED',N'ARCHIVED')) THROW 51030,'Cannot reassign a paper in review or finalized.',1;
UPDATE dbo.PAPER_ASSIGNMENT SET ended_at=SYSUTCDATETIME() WHERE paper_id=@PaperId AND ended_at IS NULL;
DECLARE @RoleId int=(SELECT TOP(1) user_role_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'HOD' AND (department_id=@Dept OR department_id IS NULL) ORDER BY user_role_id);
INSERT dbo.PAPER_ASSIGNMENT(paper_id,setter_user_id,assigned_by_user_role_id,assigned_at,due_at) VALUES(@PaperId,@TeacherId,@RoleId,SYSUTCDATETIME(),@DueAt);
INSERT dbo.PAPER_PARTICIPANT(paper_id,teacher_user_id,joined_at)
SELECT DISTINCT @PaperId,r.teacher_user_id,SYSUTCDATETIME() FROM dbo.vw_RequiredCoverage r WHERE r.course_exam_id=@ExamId AND NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT pp WHERE pp.paper_id=@PaperId AND pp.teacher_user_id=r.teacher_user_id);
INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,event_type,message_text,created_at) VALUES(@TeacherId,@PaperId,N'PAPER_ASSIGNED',N'You have been assigned to set the paper.',SYSUTCDATETIME());
SELECT @PaperId AS paper_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',57); SET NOEXEC ON; END;
GO
-- Setter creates first draft or a correction revision. Existing question versions are reused read-only until replaced.
CREATE OR ALTER PROCEDURE dbo.usp_StartPaperRevision
@ActorId int,@PaperId int,@Reason nvarchar(500)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @ExamId int,@Status nvarchar(40),@Previous int,@Revision int,@New int;
SELECT @ExamId=course_exam_id,@Status=workflow_status FROM dbo.PAPER WITH(UPDLOCK,HOLDLOCK) WHERE paper_id=@PaperId AND deleted_at IS NULL;
IF @ExamId IS NULL OR @Status NOT IN(N'ASSIGNED',N'DRAFT',N'CHANGES_REQUESTED') THROW 51030,'Paper cannot start a revision in this state.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) THROW 51030,'Only the setter can start a revision.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_EXAM WHERE course_exam_id=@ExamId AND scope_locked_at IS NOT NULL) THROW 51030,'HOD must lock common topics first.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND frozen_at IS NULL) THROW 51030,'An editable draft already exists; open it.',1;
SELECT TOP(1) @Previous=paper_version_id,@Revision=revision_number FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId ORDER BY revision_number DESC;
INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
SELECT @PaperId,COALESCE(@Revision,0)+1,@Previous,@ActorId,SYSUTCDATETIME(),@Reason,
 (SELECT instructions FROM dbo.PAPER_VERSION WHERE paper_version_id=@Previous),N'DRAFT',required_marks,duration_minutes FROM dbo.COURSE_EXAM WHERE course_exam_id=@ExamId;
SET @New=CONVERT(int,SCOPE_IDENTITY());
INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
SELECT @New,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@Previous;
UPDATE dbo.PAPER SET workflow_status=N'DRAFT' WHERE paper_id=@PaperId;
SELECT * FROM dbo.vw_PaperVersionSummary WHERE paper_version_id=@New;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',58); SET NOEXEC ON; END;
GO
-- Saves a whole question atomically with parts/subparts and multiple CLOs. Each edit creates a new question revision; prior CLO checks do not carry over.
CREATE OR ALTER PROCEDURE dbo.usp_SaveQuestion
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Prompt nvarchar(max),@Difficulty nvarchar(40),
@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max),@PaperItemId int=NULL,@Placement nvarchar(40)=N'EXTRA' 
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@ExamId int,@Actual binary(8),@Frozen datetime2(0),@QId int,@OldQV int,@NewQV int,@Revision int,@IsSetter bit=0;
SELECT @PaperId=v.paper_id,@ExamId=p.course_exam_id,@Actual=v.row_version,@Frozen=v.frozen_at FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF @PaperId IS NULL OR @Frozen IS NOT NULL OR @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51031,'Draft missing, frozen or stale. Reload.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND revision_number>(SELECT revision_number FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId)) THROW 51031,'Only latest draft is editable.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT WHERE paper_id=@PaperId AND teacher_user_id=@ActorId AND left_at IS NULL) THROW 51031,'Not a paper contributor.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) SET @IsSetter=1;
IF @IsSetter=0 AND @Placement<>N'EXTRA' THROW 51031,'Contributors add extra questions; setter selects MAIN questions.',1;
IF @PaperItemId IS NOT NULL BEGIN
 SELECT @QId=qv.question_id,@OldQV=qv.question_version_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id
 WHERE i.paper_item_id=@PaperItemId AND i.paper_version_id=@VersionId AND (@IsSetter=1 OR (q.author_user_id=@ActorId AND i.placement=N'EXTRA'));
 IF @QId IS NULL THROW 51031,'Question not found or cannot be edited by you.',1;
END;
IF NULLIF(LTRIM(RTRIM(@Prompt)),N'') IS NULL OR ISJSON(@PartsJson)<>1 OR ISJSON(@CloMappingsJson)<>1 THROW 51031,'Prompt, parts JSON and mappings JSON are required.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 SELECT @VersionId,@NewQV,@Placement,COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement;
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT @PaperItemId AS paper_item_id,@NewQV AS question_version_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',59); SET NOEXEC ON; END;
GO
-- Setter includes/removes a question from the actual exam by moving it between MAIN and EXTRA.
CREATE OR ALTER PROCEDURE dbo.usp_MovePaperItem
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@PaperItemId int,@Placement nvarchar(40)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
IF @Placement NOT IN(N'MAIN',N'EXTRA') THROW 51031,'Placement must be MAIN or EXTRA.',1;
UPDATE dbo.PAPER_ITEM SET placement=@Placement,sort_order=(SELECT COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement) WHERE paper_item_id=@PaperItemId AND paper_version_id=@VersionId;
IF @@ROWCOUNT=0 THROW 51031,'Paper item not found.',1;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',60); SET NOEXEC ON; END;
GO
-- Drag/drop reorder: submit all tab item IDs in their desired order. Returns new concurrency token.
CREATE OR ALTER PROCEDURE dbo.usp_ReorderPaperItems
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Placement nvarchar(40),@OrderJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
IF ISJSON(@OrderJson)<>1 THROW 51031,'Order must be a JSON ID array.',1;
IF @Placement IS NULL OR @Placement NOT IN(N'MAIN',N'EXTRA') THROW 51031,'Placement must be MAIN or EXTRA.',1;
DECLARE @Order TABLE(id int PRIMARY KEY,n int UNIQUE);
INSERT @Order SELECT CONVERT(int,value),CONVERT(int,[key])+1 FROM OPENJSON(@OrderJson);
IF (SELECT COUNT(*) FROM @Order)<>(SELECT COUNT(*) FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement)
 OR EXISTS(SELECT 1 FROM @Order x WHERE NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_item_id=x.id AND paper_version_id=@VersionId AND placement=@Placement)) THROW 51031,'Supply every item in this tab exactly once.',1;
DECLARE @Offset int=(SELECT COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement);
UPDATE dbo.PAPER_ITEM SET sort_order=sort_order+@Offset WHERE paper_version_id=@VersionId AND placement=@Placement;
UPDATE i SET sort_order=x.n,display_number=CONVERT(nvarchar(200),x.n) FROM dbo.PAPER_ITEM i JOIN @Order x ON x.id=i.paper_item_id;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',61); SET NOEXEC ON; END;
GO
-- Setter edits paper instructions while draft is editable.
CREATE OR ALTER PROCEDURE dbo.usp_SavePaperInstructions
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Instructions nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
UPDATE dbo.PAPER_VERSION SET instructions=@Instructions,content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',62); SET NOEXEC ON; END;
GO
-- Six result sets: header/totals, questions, parts, CLO results, comments, teachers/sections.
CREATE OR ALTER PROCEDURE dbo.usp_GetPaperWorkspace
@ActorId int,@VersionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT ce.*,v.paper_version_id,v.revision_number,v.instructions,v.frozen_at,v.row_version,ps.added_marks,ps.main_question_count FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.vw_PaperVersionSummary ps ON ps.paper_version_id=v.paper_version_id WHERE v.paper_version_id=@VersionId;
SELECT i.*,qv.prompt_text,qv.difficulty,q.author_user_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id WHERE i.paper_version_id=@VersionId ORDER BY i.placement,i.sort_order;
SELECT qp.* FROM dbo.QUESTION_PART qp JOIN dbo.PAPER_ITEM i ON i.question_version_id=qp.question_version_id WHERE i.paper_version_id=@VersionId ORDER BY i.sort_order,qp.part_order;
SELECT m.*,c.clo_code,c.clo_statement,ck.check_status,ck.explanation FROM dbo.CLO_MAPPING m JOIN dbo.PAPER_ITEM i ON i.question_version_id=m.question_version_id JOIN dbo.EXAM_CLO ec ON ec.exam_clo_id=m.exam_clo_id JOIN dbo.CLO c ON c.clo_id=ec.clo_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId;
SELECT * FROM dbo.COMMENT WHERE paper_version_id=@VersionId ORDER BY comment_id;
SELECT * FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@Exam;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',63); SET NOEXEC ON; END;
GO
-- Returns version history and decisions for one paper; allows past versions to remain reviewable.
CREATE OR ALTER PROCEDURE dbo.usp_GetPaperVersions
@ActorId int,@PaperId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @Exam int=(SELECT course_exam_id FROM dbo.PAPER WHERE paper_id=@PaperId);
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT v.*,s.submission_id,s.submitted_at FROM dbo.vw_PaperVersionSummary v LEFT JOIN dbo.PAPER_SUBMISSION s ON s.paper_version_id=v.paper_version_id WHERE v.paper_id=@PaperId ORDER BY v.revision_number DESC;
SELECT r.* FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id WHERE v.paper_id=@PaperId ORDER BY r.review_id;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',64); SET NOEXEC ON; END;
GO
-- HOD records an explained manual alignment check. Merely selecting CLO-1 does not prove alignment.
CREATE OR ALTER PROCEDURE dbo.usp_ReviewCLOMapping
@ActorId int,@MappingId int,@Status nvarchar(30),@Explanation nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=o.lead_department_id FROM dbo.CLO_MAPPING m JOIN dbo.EXAM_CLO ec ON ec.exam_clo_id=m.exam_clo_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=ec.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE m.mapping_id=@MappingId;
IF @Dept IS NULL THROW 51040,'Mapping not found.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF NULLIF(LTRIM(RTRIM(@Explanation)),N'') IS NULL THROW 51040,'Explain the CLO alignment decision.',1;
INSERT dbo.CLO_MAPPING_CHECK(mapping_id,check_status,explanation,checker_version) VALUES(@MappingId,@Status,@Explanation,N'HUMAN-HOD-v1');
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',65); SET NOEXEC ON; END;
GO
-- Setter submits atomically after marks, topic and CLO validation. Freezes the version and captures its scope.
CREATE OR ALTER PROCEDURE dbo.usp_SubmitPaper
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
DECLARE @PaperId int,@Exam int,@Content nvarchar(max),@SubmissionId int;
SELECT @PaperId=p.paper_id,@Exam=p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER WHERE paper_id=@PaperId AND workflow_status=N'DRAFT') THROW 51040,'Only a draft may be submitted.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.vw_PaperVersionSummary WHERE paper_version_id=@VersionId AND main_question_count>0 AND added_marks=required_marks_snapshot) THROW 51040,'MAIN question marks must equal required marks.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND NOT EXISTS(SELECT 1 FROM dbo.QUESTION_PART qp WHERE qp.question_version_id=i.question_version_id AND qp.part_kind=N'ITEM')) THROW 51040,'A MAIN question has no mark-bearing parts.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@Exam AND topic_id=qp.topic_id)) THROW 51040,'Question topic is outside the locked common topics.',1;
-- Each ITEM needs a mapping on itself or on its entire question. Group-only mapping does not cover children.
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM'
 AND NOT EXISTS(SELECT 1 FROM dbo.CLO_MAPPING m WHERE m.question_version_id=i.question_version_id AND (m.question_part_id IS NULL OR m.question_part_id=qp.question_part_id))) THROW 51040,'Every scored part needs a question-level or part-level CLO mapping.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.CLO_MAPPING m ON m.question_version_id=i.question_version_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND (ck.check_status IS NULL OR ck.check_status<>N'ALIGNED')) THROW 51040,'All claimed CLO mappings need an ALIGNED check before submission.',1;
INSERT dbo.PAPER_VERSION_COMMON_TOPIC(paper_version_id,topic_id,topic_title_snapshot) SELECT @VersionId,t.topic_id,t.topic_title FROM dbo.EXAM_COMMON_TOPIC ct JOIN dbo.TOPIC t ON t.topic_id=ct.topic_id WHERE ct.course_exam_id=@Exam;
INSERT dbo.PAPER_TOPIC_CHECK(paper_version_id,question_part_id,common_topic_id,check_status,explanation)
SELECT @VersionId,qp.question_part_id,ct.common_topic_id,N'ELIGIBLE',N'Topic belongs to the locked common-topic set.' FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id JOIN dbo.EXAM_COMMON_TOPIC ct ON ct.course_exam_id=@Exam AND ct.topic_id=qp.topic_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM';
SELECT @Content=(SELECT v.instructions,v.required_marks_snapshot,v.duration_minutes_snapshot,
 (SELECT i.placement,i.sort_order,qv.prompt_text,qv.difficulty,
 (SELECT qp.parent_part_id,qp.part_order,qp.part_text,qp.topic_id,qp.marks,qp.difficulty FROM dbo.QUESTION_PART qp WHERE qp.question_version_id=i.question_version_id ORDER BY qp.part_order FOR JSON PATH) AS parts,
 (SELECT m.question_part_id,m.exam_clo_id FROM dbo.CLO_MAPPING m WHERE m.question_version_id=i.question_version_id ORDER BY m.mapping_id FOR JSON PATH) AS mappings,
 (SELECT a.question_part_id,a.display_order,f.checksum FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id WHERE a.question_version_id=i.question_version_id ORDER BY a.display_order,a.attachment_id FOR JSON PATH) AS attachments
 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId ORDER BY i.placement,i.sort_order FOR JSON PATH) AS questions
 FROM dbo.PAPER_VERSION v WHERE v.paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
UPDATE dbo.PAPER_VERSION SET frozen_at=SYSUTCDATETIME(),content_hash=CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Content),2) WHERE paper_version_id=@VersionId;
INSERT dbo.PAPER_SUBMISSION(paper_version_id,submission_number,submitted_by_user_id,submitted_at)
SELECT @VersionId,revision_number,@ActorId,SYSUTCDATETIME() FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
SET @SubmissionId=CONVERT(int,SCOPE_IDENTITY());
UPDATE dbo.PAPER SET workflow_status=N'SUBMITTED' WHERE paper_id=@PaperId;
INSERT dbo.AUDIT_EVENT(actor_user_id,entity_type,entity_key,action,occurred_at) VALUES(@ActorId,N'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),N'SUBMITTED',SYSUTCDATETIME());
SELECT @SubmissionId AS submission_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',66); SET NOEXEC ON; END;
GO
-- HOD review first, Director final decision second. Changes requested require feedback and a new submission.
CREATE OR ALTER PROCEDURE dbo.usp_ReviewPaper
@ActorId int,@SubmissionId int,@Stage nvarchar(40),@Decision nvarchar(40),@Feedback nvarchar(max)=NULL,@DelegationId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@VersionId int,@Dept int,@Status nvarchar(40),@RoleId int,@Setter int;
SELECT @PaperId=p.paper_id,@VersionId=s.paper_version_id,@Dept=o.lead_department_id,@Status=p.workflow_status FROM dbo.PAPER_SUBMISSION s JOIN dbo.PAPER_VERSION v ON v.paper_version_id=s.paper_version_id JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE s.submission_id=@SubmissionId;
IF @PaperId IS NULL OR EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@VersionId) THROW 51040,'Submission missing or not the latest version.',1;
IF @Stage NOT IN(N'HOD',N'DIRECTOR') OR @Decision NOT IN(N'APPROVED',N'CHANGES_REQUESTED') THROW 51040,'Invalid review stage/decision.',1;
IF (@Stage=N'HOD' AND @Status<>N'SUBMITTED') OR (@Stage=N'DIRECTOR' AND @Status<>N'HOD_REVIEWED') THROW 51040,'Review is out of sequence or already decided.',1;
IF @Stage=N'HOD' BEGIN
 IF @DelegationId IS NOT NULL THROW 51040,'Director delegation does not authorize HOD review.',1;
 EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
 SELECT TOP(1) @RoleId=user_role_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'HOD' AND (department_id=@Dept OR department_id IS NULL) ORDER BY user_role_id;
END
ELSE BEGIN
 IF @DelegationId IS NULL BEGIN
  EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
  SELECT TOP(1) @RoleId=user_role_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'DIRECTOR' ORDER BY user_role_id;
 END
 ELSE IF NOT EXISTS(SELECT 1 FROM dbo.DIRECTOR_DELEGATION d JOIN dbo.vw_ActiveUserRole r ON r.user_role_id=d.grantor_user_role_id AND r.role_code=N'DIRECTOR' JOIN dbo.APP_USER u ON u.user_id=d.delegate_user_id AND u.is_active=1 WHERE d.delegation_id=@DelegationId AND d.delegate_user_id=@ActorId AND d.revoked_at IS NULL AND d.starts_at<=SYSUTCDATETIME() AND d.ends_at>SYSUTCDATETIME()) THROW 51040,'Director delegation expired or invalid.',1;
END;
IF @Decision=N'APPROVED' AND EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.CLO_MAPPING m ON m.question_version_id=i.question_version_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND (ck.check_status IS NULL OR ck.check_status<>N'ALIGNED')) THROW 51040,'CLO checks are not all aligned.',1;
INSERT dbo.REVIEW(submission_id,reviewed_version_id,reviewer_user_id,reviewer_user_role_id,delegation_id,review_stage,decision,feedback,reviewed_at)
VALUES(@SubmissionId,@VersionId,@ActorId,@RoleId,@DelegationId,@Stage,@Decision,@Feedback,SYSUTCDATETIME());
DECLARE @ReviewId int=CONVERT(int,SCOPE_IDENTITY());
UPDATE dbo.PAPER SET workflow_status=CASE WHEN @Decision=N'CHANGES_REQUESTED' THEN N'CHANGES_REQUESTED' WHEN @Stage=N'HOD' THEN N'HOD_REVIEWED' ELSE N'APPROVED' END WHERE paper_id=@PaperId;
SELECT @Setter=setter_user_id FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND ended_at IS NULL;
INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,event_type,message_text,created_at) VALUES(@Setter,@PaperId,@Decision,CONCAT(@Stage,N': ',@Decision,N'. ',@Feedback),SYSUTCDATETIME());
INSERT dbo.AUDIT_EVENT(actor_user_id,delegation_id,entity_type,entity_key,action,occurred_at) VALUES(@ActorId,@DelegationId,N'REVIEW',CONVERT(nvarchar(200),@ReviewId),@Decision,SYSUTCDATETIME());
SELECT @ReviewId AS review_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',67); SET NOEXEC ON; END;
GO
-- Adds paper/question feedback without changing frozen paper content.
CREATE OR ALTER PROCEDURE dbo.usp_AddComment
@ActorId int,@VersionId int,@Text nvarchar(max),@PaperItemId int=NULL,@ParentCommentId int=NULL,@DelegationId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 -- Checked before XACT_ABORT so a caller-owned transaction is never rolled back here.
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
 SET XACT_ABORT ON;
BEGIN TRY
BEGIN TRANSACTION;
DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
IF NULLIF(LTRIM(RTRIM(@Text)),N'') IS NULL THROW 51040,'Comment cannot be empty.',1;
DECLARE @ParentFound bit=0,@ParentItem int;
IF @ParentCommentId IS NOT NULL
BEGIN
 SELECT @ParentFound=1,@ParentItem=paper_item_id FROM dbo.COMMENT WHERE comment_id=@ParentCommentId AND paper_version_id=@VersionId;
 IF @ParentFound=0 THROW 51040,'Reply must belong to the same version.',1;
 -- A reply stays on its parent's question, or on the whole paper.
 IF @PaperItemId IS NULL SET @PaperItemId=@ParentItem;
 ELSE IF @ParentItem IS NULL OR @ParentItem<>@PaperItemId THROW 51040,'Reply must target the same question as its parent.',1;
END;
IF @PaperItemId IS NOT NULL
BEGIN
 IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_item_id=@PaperItemId AND paper_version_id=@VersionId AND placement<>N'TRASH')
  THROW 51040,'Question is outside this revision or in Trash.',1;
 -- Formal question feedback: only an authorized reviewer, on an exact submitted revision.
 -- Replies (with a parent) stay open to anyone with access to the exam, e.g. the teacher.
 IF @ParentCommentId IS NULL
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_REVIEW_VERSION WHERE paper_version_id=@VersionId)
   THROW 51040,'Question feedback is given on a submitted revision.',1;
  EXEC dbo.usp_RequireQuestionReviewer @ActorId,@VersionId,@DelegationId;
 END;
END;
INSERT dbo.COMMENT(paper_version_id,paper_item_id,parent_comment_id,author_user_id,target_type,comment_text,created_at)
OUTPUT inserted.comment_id VALUES(@VersionId,@PaperItemId,@ParentCommentId,@ActorId,CASE WHEN @PaperItemId IS NULL THEN N'PAPER' ELSE N'QUESTION' END,@Text,SYSUTCDATETIME());
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',68); SET NOEXEC ON; END;
GO
-- Records an API-generated PDF of the approved version; SQL does not generate PDF bytes.
CREATE OR ALTER PROCEDURE dbo.usp_RecordPrintExport
@ActorId int,@ApprovalReviewId int,@FileId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Exam int;
SELECT @Exam=p.course_exam_id FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE r.review_id=@ApprovalReviewId AND r.review_stage=N'DIRECTOR' AND r.decision=N'APPROVED' AND p.workflow_status IN(N'APPROVED',N'RECEIVED');
IF @Exam IS NULL THROW 51040,'A final Director approval is required.',1;
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
IF NOT EXISTS(SELECT 1 FROM dbo.FILE_ASSET WHERE file_asset_id=@FileId AND uploaded_by_user_id=@ActorId AND mime_type=N'application/pdf') THROW 51040,'Register your generated PDF first.',1;
INSERT dbo.PRINT_EXPORT(approval_review_id,requested_by_user_id,file_asset_id,generated_at) OUTPUT inserted.print_export_id VALUES(@ApprovalReviewId,@ActorId,@FileId,SYSUTCDATETIME());
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',69); SET NOEXEC ON; END;
GO
-- Data Cell records the sealed physical paper receipt once; duplicate receipt is rejected.
CREATE OR ALTER PROCEDURE dbo.usp_MarkPaperReceived
@ActorId int,@ApprovalReviewId int,@DeliveredBy int,@Remarks nvarchar(max)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
DECLARE @PaperId int;
SELECT @PaperId=p.paper_id FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id WHERE r.review_id=@ApprovalReviewId AND r.review_stage=N'DIRECTOR' AND r.decision=N'APPROVED' AND p.workflow_status=N'APPROVED';
IF @PaperId IS NULL THROW 51040,'Paper is not approved or was already received.',1;
INSERT dbo.PHYSICAL_RECEIPT(approval_review_id,received_by_user_id,delivered_by_user_id,received_at,seal_status,remarks) VALUES(@ApprovalReviewId,@ActorId,@DeliveredBy,SYSUTCDATETIME(),N'SEALED',@Remarks);
UPDATE dbo.PAPER SET workflow_status=N'RECEIVED' WHERE paper_id=@PaperId;
SELECT * FROM dbo.PHYSICAL_RECEIPT WHERE approval_review_id=@ApprovalReviewId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',70); SET NOEXEC ON; END;
GO
-- Calculates exact reuse in SQL: 3/4=75%. Separate percentage per past paper; never sums percentages. Recheck after any draft edit.
CREATE OR ALTER PROCEDURE dbo.usp_RunExactSimilarity
@ActorId int,@VersionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Exam int,@Course int,@SessionStart date,@RunId int,@Total int,@Hash nvarchar(256);
SELECT @Exam=p.course_exam_id,@Course=o.course_id,@SessionStart=s.starts_on,@Hash=v.content_hash FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id WHERE v.paper_version_id=@VersionId;
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT @Total=COUNT(*) FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=N'MAIN';
IF @Total=0 THROW 51050,'Add at least one MAIN question before checking similarity.',1;
-- Corpus: latest Director-approved version of each same-course paper in earlier sessions.
DECLARE @Sources TABLE(version_id int PRIMARY KEY);
INSERT @Sources
SELECT MAX(r.reviewed_version_id) FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id
WHERE r.review_stage=N'DIRECTOR' AND r.decision=N'APPROVED' AND o.course_id=@Course AND s.starts_on<@SessionStart AND p.deleted_at IS NULL GROUP BY p.paper_id;
DECLARE @Corpus nvarchar(max)=(SELECT CONVERT(varchar(18),row_version,1) AS workspace_token,JSON_QUERY((SELECT version_id FROM @Sources ORDER BY version_id FOR JSON PATH)) AS sources FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
INSERT dbo.SIMILARITY_RUN(paper_version_id,match_mode,algorithm_version,corpus_scope,corpus_hash,aggregation_method,run_status)
VALUES(@VersionId,N'EXACT',N'ExactText-v1: trim outer spaces; case-sensitive; stem and ordered part text/tree; ignore marks/CLOs',@Corpus,CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Corpus),2),N'Distinct current MAIN questions per source / total current MAIN questions',N'PENDING');
SET @RunId=CONVERT(int,SCOPE_IDENTITY());
DECLARE @Signatures TABLE(item_id int PRIMARY KEY,version_id int NOT NULL,sig varbinary(32) NOT NULL);
INSERT @Signatures
SELECT i.paper_item_id,i.paper_version_id,HASHBYTES('SHA2_256',
 (SELECT LTRIM(RTRIM(qv.prompt_text)) AS stem,
 (SELECT qp.part_kind,qp.part_label,LTRIM(RTRIM(qp.part_text)) AS body,parent.part_label AS parent_label,
 ROW_NUMBER() OVER(ORDER BY qp.part_order) AS position
 FROM dbo.QUESTION_PART qp LEFT JOIN dbo.QUESTION_PART parent ON parent.question_part_id=qp.parent_part_id
 WHERE qp.question_version_id=i.question_version_id ORDER BY qp.part_order FOR JSON PATH) AS parts,
 (SELECT f.checksum,a.display_order,qp.part_label FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id LEFT JOIN dbo.QUESTION_PART qp ON qp.question_part_id=a.question_part_id WHERE a.question_version_id=i.question_version_id ORDER BY a.display_order,a.attachment_id FOR JSON PATH) AS attachments
 FOR JSON PATH,WITHOUT_ARRAY_WRAPPER))
FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id
WHERE i.placement=N'MAIN' AND (i.paper_version_id=@VersionId OR EXISTS(SELECT 1 FROM @Sources s WHERE s.version_id=i.paper_version_id));
INSERT dbo.QUESTION_MATCH(similarity_run_id,current_item_id,source_item_id,similarity_percent)
SELECT @RunId,c.item_id,s.item_id,100 FROM @Signatures c JOIN @Signatures s ON s.sig=c.sig AND s.version_id<>@VersionId WHERE c.version_id=@VersionId;
INSERT dbo.PAPER_MATCH(similarity_run_id,source_paper_version_id,similarity_percent)
SELECT @RunId,src.version_id,CONVERT(decimal(10,2),100.0*COUNT(DISTINCT qm.current_item_id)/@Total)
FROM @Sources src LEFT JOIN @Signatures sig ON sig.version_id=src.version_id LEFT JOIN dbo.QUESTION_MATCH qm ON qm.source_item_id=sig.item_id AND qm.similarity_run_id=@RunId GROUP BY src.version_id;
UPDATE dbo.SIMILARITY_RUN SET run_status=N'COMPLETED',computed_at=SYSUTCDATETIME(),overall_percent=(SELECT CONVERT(decimal(10,2),100.0*COUNT(DISTINCT current_item_id)/@Total) FROM dbo.QUESTION_MATCH WHERE similarity_run_id=@RunId) WHERE similarity_run_id=@RunId;
SELECT @RunId AS similarity_run_id,@Total AS total_main_questions;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',71); SET NOEXEC ON; END;
GO
-- Bottom-sheet report: header, percentages by source, and matched question pairs.
CREATE OR ALTER PROCEDURE dbo.usp_GetSimilarityReport
@ActorId int,@RunId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @VersionId int,@Exam int;
SELECT @VersionId=sr.paper_version_id,@Exam=p.course_exam_id FROM dbo.SIMILARITY_RUN sr JOIN dbo.PAPER_VERSION v ON v.paper_version_id=sr.paper_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE sr.similarity_run_id=@RunId;
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
IF EXISTS(SELECT 1 FROM dbo.SIMILARITY_RUN sr JOIN dbo.PAPER_VERSION v ON v.paper_version_id=sr.paper_version_id WHERE sr.similarity_run_id=@RunId AND JSON_VALUE(sr.corpus_scope,'$.workspace_token')<>CONVERT(varchar(18),v.row_version,1)) THROW 51050,'Paper changed after this check; run similarity again.',1;
SELECT sr.*,ce.course_code,ce.course_title,ce.session_name,ce.exam_type,v.revision_number FROM dbo.SIMILARITY_RUN sr JOIN dbo.PAPER_VERSION v ON v.paper_version_id=sr.paper_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=p.course_exam_id WHERE sr.similarity_run_id=@RunId;
SELECT pm.source_paper_version_id,ce.session_name,ce.exam_type,ce.course_code,v.revision_number,pm.similarity_percent,
 (SELECT COUNT(DISTINCT qm.current_item_id) FROM dbo.QUESTION_MATCH qm JOIN dbo.PAPER_ITEM si ON si.paper_item_id=qm.source_item_id WHERE qm.similarity_run_id=@RunId AND si.paper_version_id=pm.source_paper_version_id) AS matched_current_questions,
 (SELECT COUNT(*) FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=N'MAIN') AS current_main_questions
FROM dbo.PAPER_MATCH pm JOIN dbo.PAPER_VERSION v ON v.paper_version_id=pm.source_paper_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=p.course_exam_id WHERE pm.similarity_run_id=@RunId ORDER BY pm.similarity_percent DESC;
SELECT qm.current_item_id,ci.sort_order AS current_question_number,cq.prompt_text AS current_question,qm.source_item_id,si.paper_version_id AS source_version_id,si.sort_order AS source_question_number,sq.prompt_text AS source_question,qm.similarity_percent
FROM dbo.QUESTION_MATCH qm JOIN dbo.PAPER_ITEM ci ON ci.paper_item_id=qm.current_item_id JOIN dbo.QUESTION_VERSION cq ON cq.question_version_id=ci.question_version_id JOIN dbo.PAPER_ITEM si ON si.paper_item_id=qm.source_item_id JOIN dbo.QUESTION_VERSION sq ON sq.question_version_id=si.question_version_id WHERE qm.similarity_run_id=@RunId ORDER BY ci.sort_order,si.paper_version_id;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',72); SET NOEXEC ON; END;
GO
-- Checker service ONLY: fetch immutable question revision IDs, part text and claimed CLO statements.
CREATE OR ALTER PROCEDURE dbo.usp_GetCheckingPayload
@VersionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 -- Trashed questions are not part of the paper and are not checked.
 SELECT i.paper_item_id,i.question_version_id,qv.prompt_text FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH';
SELECT qp.* FROM dbo.QUESTION_PART qp JOIN dbo.PAPER_ITEM i ON i.question_version_id=qp.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH';
SELECT m.mapping_id,m.question_version_id,m.question_part_id,c.clo_statement FROM dbo.CLO_MAPPING m JOIN dbo.PAPER_ITEM i ON i.question_version_id=m.question_version_id JOIN dbo.EXAM_CLO ec ON ec.exam_clo_id=m.exam_clo_id JOIN dbo.CLO c ON c.clo_id=ec.clo_id WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH';
SELECT a.attachment_id,a.question_version_id,a.question_part_id,f.storage_key,f.mime_type,f.checksum
FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.PAPER_ITEM i ON i.question_version_id=a.question_version_id
JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH';
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',73); SET NOEXEC ON; END;
GO
-- Checker service ONLY: stores explained alignment results. SQL does not infer semantic alignment.
CREATE OR ALTER PROCEDURE dbo.usp_SaveCLOCheckResults
@VersionId int,@CheckerVersion nvarchar(100),@ResultsJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
IF ISJSON(@ResultsJson)<>1 OR NULLIF(@CheckerVersion,N'') IS NULL THROW 51050,'Checker version and results JSON required.',1;
DECLARE @Results TABLE(mapping_id int PRIMARY KEY,status nvarchar(30) NOT NULL,explanation nvarchar(max) NOT NULL);
INSERT @Results SELECT mapping_id,status,explanation FROM OPENJSON(@ResultsJson) WITH(mapping_id int,status nvarchar(30),explanation nvarchar(max));
IF EXISTS(SELECT 1 FROM @Results x WHERE NOT EXISTS(SELECT 1 FROM dbo.CLO_MAPPING m JOIN dbo.PAPER_ITEM i ON i.question_version_id=m.question_version_id WHERE m.mapping_id=x.mapping_id AND i.paper_version_id=@VersionId)) THROW 51050,'Result does not belong to this version.',1;
INSERT dbo.CLO_MAPPING_CHECK(mapping_id,check_status,explanation,checker_version) SELECT mapping_id,status,explanation,@CheckerVersion FROM @Results;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',74); SET NOEXEC ON; END;
GO
-- Queues a semantic check; API worker computes scores. Semantic percentages are not exact question reuse.
CREATE OR ALTER PROCEDURE dbo.usp_StartSemanticSimilarity
@ActorId int,@VersionId int,@AlgorithmVersion nvarchar(200)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Exam int,@Course int,@Start date,@Corpus nvarchar(max),@RunId int;
SELECT @Exam=p.course_exam_id,@Course=o.course_id,@Start=s.starts_on FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id WHERE v.paper_version_id=@VersionId;
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=N'MAIN') THROW 51050,'MAIN questions required.',1;
DECLARE @Sources TABLE(version_id int PRIMARY KEY);
INSERT @Sources SELECT MAX(r.reviewed_version_id) FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id WHERE r.review_stage=N'DIRECTOR' AND r.decision=N'APPROVED' AND o.course_id=@Course AND s.starts_on<@Start AND p.deleted_at IS NULL GROUP BY p.paper_id;
SELECT @Corpus=(SELECT CONVERT(varchar(18),row_version,1) AS workspace_token,JSON_QUERY((SELECT version_id FROM @Sources ORDER BY version_id FOR JSON PATH)) AS sources FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
INSERT dbo.SIMILARITY_RUN(paper_version_id,match_mode,algorithm_version,corpus_scope,corpus_hash,aggregation_method,run_status)
VALUES(@VersionId,N'SEMANTIC',@AlgorithmVersion,@Corpus,CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Corpus),2),N'Average best source-question score per current MAIN question; absent pairs=0',N'PENDING');
SET @RunId=CONVERT(int,SCOPE_IDENTITY());
SELECT @RunId AS similarity_run_id,@Corpus AS corpus_scope;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',75); SET NOEXEC ON; END;
GO
-- Checker service ONLY: validates semantic pairs and calculates per-source averages; omitted pairs score zero.
CREATE OR ALTER PROCEDURE dbo.usp_CompleteSemanticSimilarity
@RunId int,@MatchesJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Version int,@Scope nvarchar(max),@Total int;
SELECT @Version=paper_version_id,@Scope=corpus_scope FROM dbo.SIMILARITY_RUN WITH(UPDLOCK,HOLDLOCK) WHERE similarity_run_id=@RunId AND match_mode=N'SEMANTIC' AND run_status=N'PENDING';
IF @Version IS NULL OR ISJSON(@MatchesJson)<>1 THROW 51050,'Pending semantic run and JSON results required.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_version_id=@Version AND CONVERT(varchar(18),row_version,1)=JSON_VALUE(@Scope,'$.workspace_token')) THROW 51050,'Draft changed during the check. Start again.',1;
DECLARE @Matches TABLE(current_item_id int,source_item_id int,score decimal(10,2) NOT NULL,PRIMARY KEY(current_item_id,source_item_id));
INSERT @Matches SELECT current_item_id,source_item_id,score FROM OPENJSON(@MatchesJson) WITH(current_item_id int,source_item_id int,score decimal(10,2));
IF EXISTS(SELECT 1 FROM @Matches m WHERE score<0 OR score>100
 OR NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i WHERE i.paper_item_id=m.current_item_id AND i.paper_version_id=@Version AND i.placement=N'MAIN')
 OR NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN OPENJSON(@Scope,'$.sources') WITH(version_id int) src ON src.version_id=i.paper_version_id WHERE i.paper_item_id=m.source_item_id AND i.placement=N'MAIN')) THROW 51050,'Invalid score or current/source question outside the corpus.',1;
SELECT @Total=COUNT(*) FROM dbo.PAPER_ITEM WHERE paper_version_id=@Version AND placement=N'MAIN';
INSERT dbo.QUESTION_MATCH(similarity_run_id,current_item_id,source_item_id,similarity_percent) SELECT @RunId,current_item_id,source_item_id,score FROM @Matches;
INSERT dbo.PAPER_MATCH(similarity_run_id,source_paper_version_id,similarity_percent)
SELECT @RunId,src.version_id,CONVERT(decimal(10,2),SUM(COALESCE(best.score,0))/@Total)
FROM OPENJSON(@Scope,'$.sources') WITH(version_id int) src CROSS JOIN dbo.PAPER_ITEM cur
OUTER APPLY(SELECT MAX(m.score) AS score FROM @Matches m JOIN dbo.PAPER_ITEM si ON si.paper_item_id=m.source_item_id WHERE m.current_item_id=cur.paper_item_id AND si.paper_version_id=src.version_id) best
WHERE cur.paper_version_id=@Version AND cur.placement=N'MAIN' GROUP BY src.version_id;
UPDATE dbo.SIMILARITY_RUN SET run_status=N'COMPLETED',computed_at=SYSUTCDATETIME(),overall_percent=(SELECT CONVERT(decimal(10,2),SUM(COALESCE(x.score,0))/@Total) FROM dbo.PAPER_ITEM ci OUTER APPLY(SELECT MAX(score) AS score FROM @Matches m WHERE m.current_item_id=ci.paper_item_id) x WHERE ci.paper_version_id=@Version AND ci.placement=N'MAIN') WHERE similarity_run_id=@RunId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',76); SET NOEXEC ON; END;
GO
-- Checker service ONLY: marks a failed/cancelled pending check so UI can offer retry.
CREATE OR ALTER PROCEDURE dbo.usp_FailSimilarityRun
@RunId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
UPDATE dbo.SIMILARITY_RUN SET run_status=N'FAILED',computed_at=SYSUTCDATETIME() WHERE similarity_run_id=@RunId AND run_status=N'PENDING';
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',77); SET NOEXEC ON; END;
GO
-- Role-scoped dashboard counts. Optional historic filter does not alter the global current exam.
CREATE OR ALTER PROCEDURE dbo.usp_GetDashboard
@ActorId int,@ExamCycleId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId) THROW 51001,'Active role required.',1;
SET @ExamCycleId=COALESCE(@ExamCycleId,(SELECT active_exam_cycle_id FROM dbo.SYSTEM_SETTINGS WHERE settings_id=1));
SELECT @ExamCycleId AS exam_cycle_id;
SELECT workflow_status,COUNT(*) AS paper_count FROM dbo.vw_PaperList p WHERE p.exam_cycle_id=@ExamCycleId AND p.deleted_at IS NULL AND dbo.fn_CanAccessExam(@ActorId,p.course_exam_id)=1 GROUP BY workflow_status;
SELECT COUNT(*) AS unread_notifications FROM dbo.NOTIFICATION WHERE recipient_user_id=@ActorId AND read_at IS NULL;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',78); SET NOEXEC ON; END;
GO
-- Paginated current/past paper list with status and course search filters.
CREATE OR ALTER PROCEDURE dbo.usp_ListPapers
@ActorId int,@ExamCycleId int=NULL,@Status nvarchar(40)=NULL,@Search nvarchar(200)=NULL,@Page int=1,@PageSize int=20
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @Page<1 OR @PageSize<1 OR @PageSize>100 THROW 51060,'Page >=1; page size 1..100.',1;
SET @ExamCycleId=COALESCE(@ExamCycleId,(SELECT active_exam_cycle_id FROM dbo.SYSTEM_SETTINGS WHERE settings_id=1));
SELECT p.*,COUNT(*) OVER() AS total_rows FROM dbo.vw_PaperList p WHERE p.exam_cycle_id=@ExamCycleId AND p.deleted_at IS NULL AND dbo.fn_CanAccessExam(@ActorId,p.course_exam_id)=1
 AND (@Status IS NULL OR p.workflow_status=@Status) AND (@Search IS NULL OR p.course_title LIKE N'%'+@Search+N'%' OR p.course_code LIKE N'%'+@Search+N'%')
ORDER BY p.paper_id DESC OFFSET (@Page-1)*@PageSize ROWS FETCH NEXT @PageSize ROWS ONLY;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',79); SET NOEXEC ON; END;
GO
-- Courses for the active role and selected/default exam; includes courses not yet assigned a paper.
CREATE OR ALTER PROCEDURE dbo.usp_ListMyCourses
@ActorId int,@ExamCycleId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SET @ExamCycleId=COALESCE(@ExamCycleId,(SELECT active_exam_cycle_id FROM dbo.SYSTEM_SETTINGS WHERE settings_id=1));
SELECT ce.*,p.paper_id,p.workflow_status FROM dbo.vw_CourseExam ce LEFT JOIN dbo.PAPER p ON p.course_exam_id=ce.course_exam_id WHERE ce.exam_cycle_id=@ExamCycleId AND dbo.fn_CanAccessExam(@ActorId,ce.course_exam_id)=1 ORDER BY ce.course_code;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',80); SET NOEXEC ON; END;
GO
-- Returns the current user's latest 100 notifications.
CREATE OR ALTER PROCEDURE dbo.usp_GetNotifications
@ActorId int,@UnreadOnly bit=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SELECT TOP(100) notification_id,paper_id,delegation_id,event_type,message_text,created_at,read_at FROM dbo.NOTIFICATION WHERE recipient_user_id=@ActorId AND (@UnreadOnly=0 OR read_at IS NULL) ORDER BY notification_id DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',81); SET NOEXEC ON; END;
GO
-- Marks only a notification belonging to this user as read.
CREATE OR ALTER PROCEDURE dbo.usp_MarkNotificationRead
@ActorId int,@NotificationId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
UPDATE dbo.NOTIFICATION SET read_at=COALESCE(read_at,SYSUTCDATETIME()) WHERE notification_id=@NotificationId AND recipient_user_id=@ActorId;
IF @@ROWCOUNT=0 THROW 51060,'Notification not found.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',82); SET NOEXEC ON; END;
GO
-- Creates/edits a private wishlist/task item; optional paper association is access checked.
CREATE OR ALTER PROCEDURE dbo.usp_SaveWishlist
@ActorId int,@Title nvarchar(500),@Note nvarchar(max)=NULL,@DueAt datetime2(0)=NULL,@WishlistId int=NULL,@PaperId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId) THROW 51001,'Active role required.',1;
IF @PaperId IS NOT NULL BEGIN
 DECLARE @Exam int=(SELECT course_exam_id FROM dbo.PAPER WHERE paper_id=@PaperId); EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
END;
IF @WishlistId IS NULL BEGIN
 INSERT dbo.WISHLIST(owner_user_id,paper_id,title,note_text,due_at) VALUES(@ActorId,@PaperId,@Title,@Note,@DueAt); SET @WishlistId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE BEGIN
 UPDATE dbo.WISHLIST SET title=@Title,note_text=@Note,due_at=@DueAt WHERE wishlist_id=@WishlistId AND owner_user_id=@ActorId AND deleted_at IS NULL;
 IF @@ROWCOUNT=0 THROW 51060,'Wishlist item not found.',1;
END;
SELECT @WishlistId AS wishlist_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',83); SET NOEXEC ON; END;
GO
-- Completes/uncompletes, soft-deletes or restores the user's own wishlist item.
CREATE OR ALTER PROCEDURE dbo.usp_SetWishlistState
@ActorId int,@WishlistId int,@Action nvarchar(20)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
IF @Action NOT IN(N'DONE',N'UNDONE',N'TRASH',N'RESTORE') THROW 51060,'Unknown wishlist action.',1;
UPDATE dbo.WISHLIST SET is_done=CASE WHEN @Action=N'DONE' THEN 1 WHEN @Action=N'UNDONE' THEN 0 ELSE is_done END,
 deleted_at=CASE WHEN @Action=N'TRASH' THEN SYSUTCDATETIME() WHEN @Action=N'RESTORE' THEN NULL ELSE deleted_at END,
 deleted_by_user_id=CASE WHEN @Action=N'TRASH' THEN @ActorId WHEN @Action=N'RESTORE' THEN NULL ELSE deleted_by_user_id END
WHERE wishlist_id=@WishlistId AND owner_user_id=@ActorId;
IF @@ROWCOUNT=0 THROW 51060,'Wishlist item not found.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',84); SET NOEXEC ON; END;
GO
-- Returns active wishlist or trash without deleting history.
CREATE OR ALTER PROCEDURE dbo.usp_GetWishlist
@ActorId int,@Trash bit=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 SELECT * FROM dbo.WISHLIST WHERE owner_user_id=@ActorId AND ((@Trash=0 AND deleted_at IS NULL) OR (@Trash=1 AND deleted_at IS NOT NULL)) ORDER BY wishlist_id DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',85); SET NOEXEC ON; END;
GO
-- Director grants time-limited delegated approval authority to a faculty member.
CREATE OR ALTER PROCEDURE dbo.usp_GrantDirectorDelegation
@ActorId int,@DelegateId int,@StartsAt datetime2(0),@EndsAt datetime2(0),@Reason nvarchar(500)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
IF @DelegateId=@ActorId OR @EndsAt<=SYSUTCDATETIME() OR NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@DelegateId AND role_code IN(N'TEACHER',N'HOD')) THROW 51060,'Choose another active faculty member and a future expiry.',1;
DECLARE @RoleId int=(SELECT TOP(1) user_role_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'DIRECTOR' ORDER BY user_role_id);
INSERT dbo.DIRECTOR_DELEGATION(grantor_user_role_id,delegate_user_id,starts_at,ends_at,reason) OUTPUT inserted.delegation_id VALUES(@RoleId,@DelegateId,@StartsAt,@EndsAt,@Reason);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',86); SET NOEXEC ON; END;
GO
-- Director immediately revokes delegation while retaining history.
CREATE OR ALTER PROCEDURE dbo.usp_RevokeDirectorDelegation
@ActorId int,@DelegationId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
UPDATE dbo.DIRECTOR_DELEGATION SET revoked_at=SYSUTCDATETIME(),revoked_by_user_id=@ActorId WHERE delegation_id=@DelegationId AND revoked_at IS NULL;
IF @@ROWCOUNT=0 THROW 51060,'Delegation not found or already revoked.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',87); SET NOEXEC ON; END;
GO
-- Director sees delegation history; a delegate sees their own grants and expiry status.
CREATE OR ALTER PROCEDURE dbo.usp_GetDelegations
@ActorId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId) THROW 51001,'Active role required.',1;
SELECT d.*,u.full_name AS delegate_name,
 CASE WHEN d.revoked_at IS NOT NULL THEN N'REVOKED' WHEN d.ends_at<=SYSUTCDATETIME() THEN N'EXPIRED' WHEN d.starts_at>SYSUTCDATETIME() THEN N'SCHEDULED' ELSE N'ACTIVE' END AS status
FROM dbo.DIRECTOR_DELEGATION d JOIN dbo.APP_USER u ON u.user_id=d.delegate_user_id
WHERE d.delegate_user_id=@ActorId OR EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'DIRECTOR') ORDER BY d.delegation_id DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',88); SET NOEXEC ON; END;
GO
-- Begins an import log after the API uploads/parses an Excel file; does not publish a datesheet.
CREATE OR ALTER PROCEDURE dbo.usp_StartImport
@ActorId int,@FileId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF NOT EXISTS(SELECT 1 FROM dbo.FILE_ASSET WHERE file_asset_id=@FileId AND uploaded_by_user_id=@ActorId) THROW 51060,'Import file does not belong to you.',1;
INSERT dbo.IMPORT_BATCH(file_asset_id,imported_by_user_id,import_status,rows_added,rows_updated,rows_failed,started_at) OUTPUT inserted.import_batch_id VALUES(@FileId,@ActorId,N'PENDING',0,0,0,SYSUTCDATETIME());
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',89); SET NOEXEC ON; END;
GO
-- Finishes an import log with counts and row-level errors after calling academic setup procedures.
CREATE OR ALTER PROCEDURE dbo.usp_FinishImport
@ActorId int,@ImportId int,@Status nvarchar(40),@Added int,@Updated int,@ErrorsJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF @Status NOT IN(N'COMPLETED',N'PARTIAL',N'FAILED') OR ISJSON(@ErrorsJson)<>1 THROW 51060,'Invalid final status/errors JSON.',1;
UPDATE dbo.IMPORT_BATCH SET import_status=@Status,rows_added=@Added,rows_updated=@Updated,rows_failed=(SELECT COUNT(*) FROM OPENJSON(@ErrorsJson)),completed_at=SYSUTCDATETIME() WHERE import_batch_id=@ImportId AND imported_by_user_id=@ActorId AND import_status=N'PENDING';
IF @@ROWCOUNT=0 THROW 51060,'Pending import not found.',1;
INSERT dbo.IMPORT_ERROR(import_batch_id,sheet_name,row_number,column_name,error_message) SELECT @ImportId,sheet_name,row_number,column_name,error_message FROM OPENJSON(@ErrorsJson) WITH(sheet_name nvarchar(200),row_number int,column_name nvarchar(200),error_message nvarchar(max));
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',90); SET NOEXEC ON; END;
GO
-- Corrects draft topic text/order; parent changes require a new draft topic to avoid hierarchy cycles.
CREATE OR ALTER PROCEDURE dbo.usp_UpdateOutlineTopic
@ActorId int,@TopicId int,@Title nvarchar(200),@Week int=NULL,@SortOrder int=1
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.TOPIC t JOIN dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) ON o.outline_id=t.outline_id JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE t.topic_id=@TopicId AND o.published_at IS NULL;
IF @Dept IS NULL THROW 51010,'Topic missing or outline already published.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
UPDATE dbo.TOPIC SET topic_title=@Title,week_number=@Week,sort_order=@SortOrder WHERE topic_id=@TopicId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',91); SET NOEXEC ON; END;
GO
-- Corrects a CLO statement only before outline publication.
CREATE OR ALTER PROCEDURE dbo.usp_UpdateOutlineCLO
@ActorId int,@CloId int,@Code nvarchar(40),@Statement nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.CLO clo JOIN dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) ON o.outline_id=clo.outline_id JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE clo.clo_id=@CloId AND o.published_at IS NULL;
IF @Dept IS NULL THROW 51010,'CLO missing or outline already published.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
UPDATE dbo.CLO SET clo_code=@Code,clo_statement=@Statement WHERE clo_id=@CloId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',92); SET NOEXEC ON; END;
GO
-- Corrects exam configuration before drafting starts; version snapshots will not be silently overwritten.
CREATE OR ALTER PROCEDURE dbo.usp_UpdateCourseExamSettings
@ActorId int,@ExamId int,@Marks decimal(10,2),@Duration int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=o.lead_department_id FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE ce.course_exam_id=@ExamId;
IF @Dept IS NULL THROW 51010,'Exam not found.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF EXISTS(SELECT 1 FROM dbo.PAPER p JOIN dbo.PAPER_VERSION v ON v.paper_id=p.paper_id WHERE p.course_exam_id=@ExamId) THROW 51010,'Cannot change settings after a paper version exists.',1;
UPDATE dbo.COURSE_EXAM SET required_marks=@Marks,duration_minutes=@Duration WHERE course_exam_id=@ExamId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',93); SET NOEXEC ON; END;
GO
-- Ends an assignment before scope lock; then assign a replacement teacher with usp_AssignTeaching.
CREATE OR ALTER PROCEDURE dbo.usp_EndTeachingAssignment
@ActorId int,@TeachingAssignmentId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF EXISTS(SELECT 1 FROM dbo.TEACHING_ASSIGNMENT ta JOIN dbo.OFFERING_SECTION os ON os.offering_section_id=ta.offering_section_id JOIN dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) ON ce.offering_id=os.offering_id WHERE ta.teaching_assignment_id=@TeachingAssignmentId AND ce.scope_locked_at IS NOT NULL) THROW 51010,'Teaching scope is locked; cannot change the common-topic participants.',1;
UPDATE dbo.TEACHING_ASSIGNMENT SET ends_at=SYSUTCDATETIME() WHERE teaching_assignment_id=@TeachingAssignmentId AND ends_at IS NULL AND starts_at<SYSUTCDATETIME();
IF @@ROWCOUNT=0 THROW 51010,'Open assignment not found or created in the same second.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',94); SET NOEXEC ON; END;
GO
-- Dropdown data for academic setup; deliberately excludes password hashes.
CREATE OR ALTER PROCEDURE dbo.usp_GetAcademicLookups
@ActorId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF NOT EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code IN(N'DATA_CELL',N'HOD',N'DIRECTOR')) THROW 51001,'Administrative role required.',1;
SELECT * FROM dbo.DEPARTMENT ORDER BY department_name;
SELECT * FROM dbo.PROGRAM ORDER BY program_name;
SELECT * FROM dbo.ACADEMIC_SESSION ORDER BY starts_on DESC;
SELECT * FROM dbo.EXAM_CYCLE ORDER BY exam_cycle_id DESC;
SELECT * FROM dbo.COURSE ORDER BY course_code;
SELECT * FROM dbo.SECTION ORDER BY session_id,section_name;
SELECT * FROM dbo.COURSE_OUTLINE ORDER BY course_id,version_number DESC;
SELECT user_id,staff_number,full_name,email,designation,home_department_id,is_active FROM dbo.APP_USER ORDER BY full_name;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',95); SET NOEXEC ON; END;
GO
-- Lists recent academic imports and optional row errors for one selected import.
CREATE OR ALTER PROCEDURE dbo.usp_GetImportHistory
@ActorId int,@ImportId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
SELECT TOP(100) b.*,f.original_name FROM dbo.IMPORT_BATCH b JOIN dbo.FILE_ASSET f ON f.file_asset_id=b.file_asset_id WHERE @ImportId IS NULL OR b.import_batch_id=@ImportId ORDER BY b.import_batch_id DESC;
SELECT e.* FROM dbo.IMPORT_ERROR e WHERE e.import_batch_id=@ImportId ORDER BY e.row_number;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',96); SET NOEXEC ON; END;
GO
-- Archives a received paper without deleting its versions or similarity history.
CREATE OR ALTER PROCEDURE dbo.usp_ArchivePaper
@ActorId int,@PaperId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
UPDATE dbo.PAPER SET workflow_status=N'ARCHIVED',archived_at=SYSUTCDATETIME() WHERE paper_id=@PaperId AND workflow_status=N'RECEIVED';
IF @@ROWCOUNT=0 THROW 51060,'Only a received paper can be archived.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',97); SET NOEXEC ON; END;
GO
-- Setter attaches an uploaded diagram/file to a draft question/part without modifying frozen revisions.
CREATE OR ALTER PROCEDURE dbo.usp_AddQuestionAttachment
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@QuestionVersionId int,@FileId int,@PartId int=NULL,@DisplayOrder int=1
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@QuestionVersionId) THROW 51031,'Question is not in this draft.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.PAPER_VERSION v ON v.paper_version_id=i.paper_version_id WHERE i.question_version_id=@QuestionVersionId AND v.frozen_at IS NOT NULL) THROW 51031,'Save a new question revision before changing attachments reused by a frozen paper.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.FILE_ASSET WHERE file_asset_id=@FileId AND uploaded_by_user_id=@ActorId) THROW 51031,'Register your upload first.',1;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order) OUTPUT inserted.attachment_id VALUES(@QuestionVersionId,@PartId,@FileId,@DisplayOrder);
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',98); SET NOEXEC ON; END;
GO
-- Removes a draft attachment link, retaining the file asset and historical files.
CREATE OR ALTER PROCEDURE dbo.usp_RemoveQuestionAttachment
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@AttachmentId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
DECLARE @QV int=(SELECT question_version_id FROM dbo.QUESTION_ATTACHMENT WHERE attachment_id=@AttachmentId);
IF @QV IS NULL OR NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@QV) THROW 51031,'Attachment is outside this draft.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.PAPER_VERSION v ON v.paper_version_id=i.paper_version_id WHERE i.question_version_id=@QV AND v.frozen_at IS NOT NULL) THROW 51031,'Copy question to a new revision before removing its attachment.',1;
DELETE dbo.QUESTION_ATTACHMENT WHERE attachment_id=@AttachmentId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',99); SET NOEXEC ON; END;
GO
-- API resolves returned storage keys to authorized download URLs; never make paper files public.
CREATE OR ALTER PROCEDURE dbo.usp_GetQuestionAttachments
@ActorId int,@VersionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT a.*,f.original_name,f.mime_type,f.storage_key,f.checksum FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.PAPER_ITEM i ON i.question_version_id=a.question_version_id JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id WHERE i.paper_version_id=@VersionId ORDER BY a.display_order;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',100); SET NOEXEC ON; END;
GO
-- Data Cell corrects staff profile/import details; this does not grant roles or change passwords.
CREATE OR ALTER PROCEDURE dbo.usp_UpdateStaffDetails
@ActorId int,@UserId int,@FullName nvarchar(200),@Email nvarchar(256),@Designation nvarchar(100)=NULL,@Phone nvarchar(30)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
IF NULLIF(LTRIM(RTRIM(@FullName)),N'') IS NULL OR NULLIF(LTRIM(RTRIM(@Email)),N'') IS NULL THROW 51010,'Name and email required.',1;
UPDATE dbo.APP_USER SET full_name=@FullName,email=@Email,designation=@Designation,phone_number=@Phone WHERE user_id=@UserId;
IF @@ROWCOUNT=0 THROW 51010,'Staff account not found.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',101); SET NOEXEC ON; END;
GO
-- Director activates/deactivates staff without deleting their teaching or approval history.
CREATE OR ALTER PROCEDURE dbo.usp_SetStaffActive
@ActorId int,@UserId int,@IsActive bit
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
IF @UserId=@ActorId THROW 51010,'Do not deactivate your own account here.',1;
UPDATE dbo.APP_USER SET is_active=@IsActive WHERE user_id=@UserId;
IF @@ROWCOUNT=0 THROW 51010,'Staff account not found.',1;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/04_Procedures.sql',102); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: base/05_Permissions.sql
   ===================================================================== */
USE [BIIT_FYP_PaperSetting];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/05_Permissions.sql',103); SET NOEXEC ON; END;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/05_Permissions.sql',104); SET NOEXEC ON; END;
GO
-- Run once as database owner. Bind actual SQL users in deployment, not in this file.
-- App/worker SQL identities MUST NOT be db_owner, db_datawriter or db_datareader.
-- ActorId is supplied by trusted API from authenticated claims, never request-body user input.
CREATE ROLE [biit_api_executor];
CREATE ROLE [biit_checker_executor];
CREATE ROLE [biit_auth_executor];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/05_Permissions.sql',105); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON OBJECT::dbo.usp_GetCurrentExam TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetProfile TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_UpdateProfile TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetLoginRecord TO [biit_auth_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ChangePasswordHash TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_RegisterFile TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddDepartment TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddProgram TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddSession TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddSection TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddCourse TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddExamCycle TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_CreateUser TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GrantUserRole TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_EndUserRole TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_CreateOutline TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddOutlineTopic TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddOutlineCLO TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_PublishOutline TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddCourseOffering TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddOfferingSection TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AssignTeaching TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ConfigureCourseExam TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SetExamCLOs TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SaveCoverage TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetTopicCoverage TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_LockCommonTopics TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SaveDatesheetDraft TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetDatesheetPreview TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_PublishDatesheet TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetDatesheetHistory TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AssignPaperSetter TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_StartPaperRevision TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SaveQuestion TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_MovePaperItem TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ReorderPaperItems TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SavePaperInstructions TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetPaperWorkspace TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetPaperVersions TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ReviewCLOMapping TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SubmitPaper TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ReviewPaper TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_AddComment TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_RecordPrintExport TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_MarkPaperReceived TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_RunExactSimilarity TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetSimilarityReport TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetCheckingPayload TO [biit_checker_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SaveCLOCheckResults TO [biit_checker_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetDashboard TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ListPapers TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ListMyCourses TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetNotifications TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_MarkNotificationRead TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SaveWishlist TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SetWishlistState TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetWishlist TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GrantDirectorDelegation TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_RevokeDirectorDelegation TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetDelegations TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_StartImport TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_FinishImport TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_StartSemanticSimilarity TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_CompleteSemanticSimilarity TO [biit_checker_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_FailSimilarityRun TO [biit_checker_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_UpdateOutlineTopic TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_UpdateOutlineCLO TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_UpdateCourseExamSettings TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_EndTeachingAssignment TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetAcademicLookups TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetImportHistory TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_ArchivePaper TO [biit_api_executor];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/05_Permissions.sql',106); SET NOEXEC ON; END;
GO
-- DBA deployment example (replace actual user names; no credentials are included here):
-- ALTER ROLE biit_api_executor ADD MEMBER YourApiDatabaseUser;
-- ALTER ROLE biit_checker_executor ADD MEMBER YourWorkerDatabaseUser;
-- ALTER ROLE biit_auth_executor ADD MEMBER YourAuthenticationDatabaseUser;
-- SQL ownership chaining lets procedures access tables without direct table grants.
-- Do NOT grant callers direct UPDATE/DELETE on paper/question/version tables.
GRANT EXECUTE ON OBJECT::dbo.usp_AddQuestionAttachment TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_RemoveQuestionAttachment TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_GetQuestionAttachments TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_UpdateStaffDetails TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_SetStaffActive TO [biit_api_executor];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'base/05_Permissions.sql',107); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: backend/003_DatesheetCourses.sql
   ===================================================================== */
-- Run with sqlcmd -b -d <database> -v TargetDatabase=<database>.
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
   (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51000, 'Unexpected database for Phase 3.', 1;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/003_DatesheetCourses.sql',108); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetDatesheetCourses
    @ActorId int, @ExamCycleId int
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.usp_RequireRole @ActorId, N'DATA_CELL';
    IF NOT EXISTS (SELECT 1 FROM dbo.EXAM_CYCLE WHERE exam_cycle_id = @ExamCycleId)
        THROW 51021, 'Exam cycle does not exist.', 1;
    SELECT course_exam_id, course_code, course_title FROM dbo.vw_CourseExam
    WHERE exam_cycle_id = @ExamCycleId ORDER BY course_code;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/003_DatesheetCourses.sql',109); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetDatesheetCourses TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/003_DatesheetCourses.sql',110); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: backend/004_CoverageWorkspace.sql
   ===================================================================== */
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
   (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51000, 'Unexpected database for Phase 4.', 1;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/004_CoverageWorkspace.sql',111); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetCoverageWorkspace @ActorId int, @ExamId int
AS
BEGIN
    SET NOCOUNT ON;
    -- Pehle existing exam access check aur coverage ke chaar result sets.
    EXEC dbo.usp_GetTopicCoverage @ActorId, @ExamId;
    SELECT ce.scope_locked_at, p.paper_id, p.workflow_status
    FROM dbo.COURSE_EXAM ce LEFT JOIN dbo.PAPER p ON p.course_exam_id=ce.course_exam_id
    WHERE ce.course_exam_id=@ExamId;
    SELECT t.topic_id, t.topic_title FROM dbo.EXAM_COMMON_TOPIC ct
    JOIN dbo.TOPIC t ON t.topic_id=ct.topic_id
    WHERE ct.course_exam_id=@ExamId ORDER BY t.sort_order,t.topic_id;
    SELECT a.assignment_id,a.paper_id,a.setter_user_id,u.full_name,a.assigned_by_user_role_id,
           a.assigned_at,a.due_at,a.ended_at
    FROM dbo.PAPER p JOIN dbo.PAPER_ASSIGNMENT a ON a.paper_id=p.paper_id
    JOIN dbo.APP_USER u ON u.user_id=a.setter_user_id
    WHERE p.course_exam_id=@ExamId ORDER BY a.assignment_id DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/004_CoverageWorkspace.sql',112); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetCoverageWorkspace TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/004_CoverageWorkspace.sql',113); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: backend/005_AttachDraftFile.sql
   ===================================================================== */
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
   (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51000, 'Unexpected database for Phase 5.', 1;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/005_AttachDraftFile.sql',114); SET NOEXEC ON; END;
GO
-- File registration aur attachment link aik transaction mein save hon.
CREATE OR ALTER PROCEDURE dbo.usp_AttachDraftFile
    @ActorId int, @VersionId int, @ExpectedRowVersion binary(8), @QuestionVersionId int,
    @PartId int=NULL, @DisplayOrder int, @StorageKey nvarchar(256), @OriginalName nvarchar(256),
    @MimeType nvarchar(128), @Checksum nvarchar(256)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>0 THROW 51000,'Call without an outer transaction.',1;
    BEGIN TRANSACTION;
    BEGIN TRY
        EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
        IF NOT EXISTS (SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@QuestionVersionId)
            THROW 51031,'Question is outside this draft.',1;
        IF EXISTS (SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.PAPER_VERSION v ON v.paper_version_id=i.paper_version_id
                   WHERE i.question_version_id=@QuestionVersionId AND v.frozen_at IS NOT NULL)
            THROW 51003,'Create a new question revision before changing historical attachments.',1;
        IF @PartId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.QUESTION_PART WHERE question_part_id=@PartId AND question_version_id=@QuestionVersionId)
            THROW 51031,'Part is outside this question revision.',1;
        INSERT dbo.FILE_ASSET(uploaded_by_user_id,storage_key,original_name,mime_type,checksum,created_at)
        VALUES(@ActorId,@StorageKey,@OriginalName,@MimeType,@Checksum,SYSUTCDATETIME());
        DECLARE @FileId int=CONVERT(int,SCOPE_IDENTITY());
        INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
        VALUES(@QuestionVersionId,@PartId,@FileId,@DisplayOrder);
        DECLARE @AttachmentId int=CONVERT(int,SCOPE_IDENTITY());
        UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
        SELECT @AttachmentId AS attachment_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/005_AttachDraftFile.sql',115); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_AttachDraftFile TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/005_AttachDraftFile.sql',116); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetQuestionRevisionHistory @ActorId int,@QuestionVersionId int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Question int,@Exam int;
    SELECT @Question=q.question_id,@Exam=p.course_exam_id FROM dbo.QUESTION_VERSION v
    JOIN dbo.QUESTION q ON q.question_id=v.question_id JOIN dbo.PAPER p ON p.paper_id=q.paper_id
    WHERE v.question_version_id=@QuestionVersionId;
    EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
    SELECT question_version_id,question_id,revision_number,prompt_text,difficulty,created_at,created_by_user_id
    FROM dbo.QUESTION_VERSION WHERE question_id=@Question ORDER BY revision_number DESC;
    SELECT part.* FROM dbo.QUESTION_PART part JOIN dbo.QUESTION_VERSION v ON v.question_version_id=part.question_version_id
    WHERE v.question_id=@Question ORDER BY v.revision_number DESC,part.part_order;
    SELECT m.mapping_id,m.question_version_id,m.question_part_id,m.exam_clo_id FROM dbo.CLO_MAPPING m
    JOIN dbo.QUESTION_VERSION v ON v.question_version_id=m.question_version_id WHERE v.question_id=@Question;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/005_AttachDraftFile.sql',117); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetQuestionRevisionHistory TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/005_AttachDraftFile.sql',118); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: backend/007_ReviewWorkflow.sql
   ===================================================================== */
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
    (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51000,'Unexpected database for Phase 7.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',119); SET NOEXEC ON; END;
GO
-- Ek setter submission ke neeche asal aur Director ki frozen revisions review ho sakti hain.
IF OBJECT_ID('dbo.PAPER_REVIEW_VERSION','U') IS NULL
BEGIN
    CREATE TABLE dbo.PAPER_REVIEW_VERSION(
        submission_id int NOT NULL REFERENCES dbo.PAPER_SUBMISSION(submission_id),
        paper_version_id int NOT NULL PRIMARY KEY REFERENCES dbo.PAPER_VERSION(paper_version_id),
        UNIQUE(submission_id,paper_version_id)
    );
    INSERT dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id)
    SELECT submission_id,paper_version_id FROM dbo.PAPER_SUBMISSION;
    ALTER TABLE dbo.REVIEW ADD CONSTRAINT FK_Review_ExactVersion FOREIGN KEY(submission_id,reviewed_version_id)
        REFERENCES dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id);
    ALTER TABLE dbo.REVIEW DROP CONSTRAINT FK_Review_SubmissionVersion;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',120); SET NOEXEC ON; END;
GO
-- Har nayi submission ka asal version bhi isi foreign key ke zariye mehfooz rehta hai.
CREATE OR ALTER TRIGGER dbo.tr_RegisterSubmittedVersion ON dbo.PAPER_SUBMISSION AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id)
    SELECT submission_id,paper_version_id FROM inserted;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',121); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RequireDirectorAuthority
    @ActorId int, @DelegationId int, @RoleId int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    IF @DelegationId IS NULL
    BEGIN
        EXEC dbo.usp_RequireRole @ActorId,N'DIRECTOR';
        SELECT TOP(1) @RoleId=user_role_id FROM dbo.vw_ActiveUserRole
        WHERE user_id=@ActorId AND role_code='DIRECTOR' ORDER BY user_role_id;
    END
    ELSE IF NOT EXISTS (
        SELECT 1 FROM dbo.DIRECTOR_DELEGATION d WITH(UPDLOCK,HOLDLOCK)
        JOIN dbo.vw_ActiveUserRole r ON r.user_role_id=d.grantor_user_role_id AND r.role_code='DIRECTOR'
        JOIN dbo.APP_USER u ON u.user_id=d.delegate_user_id AND u.is_active=1
        WHERE d.delegation_id=@DelegationId AND d.delegate_user_id=@ActorId AND d.revoked_at IS NULL
            AND d.starts_at<=SYSUTCDATETIME() AND d.ends_at>SYSUTCDATETIME()
    ) THROW 51040,'Director delegation expired or invalid.',1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',122); SET NOEXEC ON; END;
GO
-- Dono raaston par wohi marks, topics, mappings aur content snapshot check hota hai.
CREATE OR ALTER PROCEDURE dbo.usp_FreezeReviewVersion
    @VersionId int,@Exam int,@RequireAlignment bit
AS
BEGIN
SET NOCOUNT ON;
DECLARE @Content nvarchar(max);
IF NOT EXISTS(SELECT 1 FROM dbo.vw_PaperVersionSummary WHERE paper_version_id=@VersionId AND main_question_count>0 AND added_marks=required_marks_snapshot) THROW 51040,'MAIN question marks must equal required marks.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND NOT EXISTS(SELECT 1 FROM dbo.QUESTION_PART qp WHERE qp.question_version_id=i.question_version_id AND qp.part_kind=N'ITEM')) THROW 51040,'A MAIN question has no mark-bearing parts.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@Exam AND topic_id=qp.topic_id)) THROW 51040,'Question topic is outside the locked common topics.',1;
-- Each ITEM needs a mapping on itself or on its entire question. Group-only mapping does not cover children.
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM'
 AND NOT EXISTS(SELECT 1 FROM dbo.CLO_MAPPING m WHERE m.question_version_id=i.question_version_id AND (m.question_part_id IS NULL OR m.question_part_id=qp.question_part_id))) THROW 51040,'Every scored part needs a question-level or part-level CLO mapping.',1;
IF @RequireAlignment=1 AND EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.CLO_MAPPING m ON m.question_version_id=i.question_version_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND (ck.check_status IS NULL OR ck.check_status<>N'ALIGNED')) THROW 51040,'All claimed CLO mappings need an ALIGNED check before submission.',1;
INSERT dbo.PAPER_VERSION_COMMON_TOPIC(paper_version_id,topic_id,topic_title_snapshot) SELECT @VersionId,t.topic_id,t.topic_title FROM dbo.EXAM_COMMON_TOPIC ct JOIN dbo.TOPIC t ON t.topic_id=ct.topic_id WHERE ct.course_exam_id=@Exam;
INSERT dbo.PAPER_TOPIC_CHECK(paper_version_id,question_part_id,common_topic_id,check_status,explanation)
SELECT @VersionId,qp.question_part_id,ct.common_topic_id,N'ELIGIBLE',N'Topic belongs to the locked common-topic set.' FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id JOIN dbo.EXAM_COMMON_TOPIC ct ON ct.course_exam_id=@Exam AND ct.topic_id=qp.topic_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM';
SELECT @Content=(SELECT v.instructions,v.required_marks_snapshot,v.duration_minutes_snapshot,
 (SELECT i.placement,i.sort_order,qv.prompt_text,qv.difficulty,
 (SELECT qp.parent_part_id,qp.part_order,qp.part_text,qp.topic_id,qp.marks,qp.difficulty FROM dbo.QUESTION_PART qp WHERE qp.question_version_id=i.question_version_id ORDER BY qp.part_order FOR JSON PATH) AS parts,
 (SELECT m.question_part_id,m.exam_clo_id FROM dbo.CLO_MAPPING m WHERE m.question_version_id=i.question_version_id ORDER BY m.mapping_id FOR JSON PATH) AS mappings,
 (SELECT a.question_part_id,a.display_order,f.checksum FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id WHERE a.question_version_id=i.question_version_id ORDER BY a.display_order,a.attachment_id FOR JSON PATH) AS attachments
 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId ORDER BY i.placement,i.sort_order FOR JSON PATH) AS questions
 FROM dbo.PAPER_VERSION v WHERE v.paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
UPDATE dbo.PAPER_VERSION SET frozen_at=SYSUTCDATETIME(),content_hash=CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Content),2) WHERE paper_version_id=@VersionId;

END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',123); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SubmitPaper
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
DECLARE @PaperId int,@Exam int,@SubmissionId int;
SELECT @PaperId=p.paper_id,@Exam=p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER WHERE paper_id=@PaperId AND workflow_status=N'DRAFT') THROW 51040,'Only a draft may be submitted.',1;
EXEC dbo.usp_FreezeReviewVersion @VersionId,@Exam,1;
INSERT dbo.PAPER_SUBMISSION(paper_version_id,submission_number,submitted_by_user_id,submitted_at)
SELECT @VersionId,revision_number,@ActorId,SYSUTCDATETIME() FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
SET @SubmissionId=CONVERT(int,SCOPE_IDENTITY());

UPDATE dbo.PAPER SET workflow_status=N'SUBMITTED' WHERE paper_id=@PaperId;
INSERT dbo.AUDIT_EVENT(actor_user_id,entity_type,entity_key,action,occurred_at) VALUES(@ActorId,N'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),N'SUBMITTED',SYSUTCDATETIME());
SELECT @SubmissionId AS submission_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',124); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SaveQuestion
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Prompt nvarchar(max),@Difficulty nvarchar(40),
@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max),@PaperItemId int=NULL,@Placement nvarchar(40)=N'EXTRA',@ReviewSubmissionId int=NULL,@EditReason nvarchar(500)=NULL,@DelegationId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@ExamId int,@Actual binary(8),@Frozen datetime2(0),@QId int,@OldQV int,@NewQV int,@Revision int,@IsSetter bit=0;
DECLARE @SourceVersion int=@VersionId,@SourceQuestion int,@RoleId int;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
    SELECT @PaperId=p.paper_id,@ExamId=p.course_exam_id FROM dbo.PAPER_REVIEW_VERSION link
    JOIN dbo.PAPER_VERSION v ON v.paper_version_id=link.paper_version_id
    JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id
    WHERE link.submission_id=@ReviewSubmissionId AND link.paper_version_id=@SourceVersion
      AND v.frozen_at IS NOT NULL AND v.row_version=@ExpectedRowVersion
      AND p.workflow_status IN ('SUBMITTED','HOD_REVIEWED');
    IF @PaperId IS NULL OR EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@SourceVersion)
        THROW 51040,'Review revision is stale or closed.',1;
    IF NULLIF(TRIM(@EditReason),'') IS NULL THROW 51031,'Explain the revision.',1;
    SELECT @SourceQuestion=question_version_id FROM dbo.PAPER_ITEM
    WHERE paper_version_id=@SourceVersion AND paper_item_id=@PaperItemId;
    IF @SourceQuestion IS NULL THROW 51031,'Select an item from the reviewed version.',1;
    INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,
        revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
    SELECT paper_id,revision_number+1,@SourceVersion,@ActorId,SYSUTCDATETIME(),@EditReason,instructions,
        'DRAFT',required_marks_snapshot,duration_minutes_snapshot FROM dbo.PAPER_VERSION WHERE paper_version_id=@SourceVersion;
    SET @VersionId=CONVERT(int,SCOPE_IDENTITY());
    INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
    SELECT @VersionId,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@SourceVersion;
    SELECT @PaperItemId=paper_item_id FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@SourceQuestion;
    SET @IsSetter=1; -- Is branch mein sirf tasdeeq shuda Director copied item edit karta hai.
END
ELSE
BEGIN
SELECT @PaperId=v.paper_id,@ExamId=p.course_exam_id,@Actual=v.row_version,@Frozen=v.frozen_at FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF @PaperId IS NULL OR @Frozen IS NOT NULL OR @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51031,'Draft missing, frozen or stale. Reload.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND revision_number>(SELECT revision_number FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId)) THROW 51031,'Only latest draft is editable.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT WHERE paper_id=@PaperId AND teacher_user_id=@ActorId AND left_at IS NULL) THROW 51031,'Not a paper contributor.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) SET @IsSetter=1;
IF @IsSetter=0 AND @Placement<>N'EXTRA' THROW 51031,'Contributors add extra questions; setter selects MAIN questions.',1;
END;
IF @PaperItemId IS NOT NULL BEGIN
 SELECT @QId=qv.question_id,@OldQV=qv.question_version_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id
 WHERE i.paper_item_id=@PaperItemId AND i.paper_version_id=@VersionId AND (@IsSetter=1 OR (q.author_user_id=@ActorId AND i.placement=N'EXTRA'));
 IF @QId IS NULL THROW 51031,'Question not found or cannot be edited by you.',1;
END;
IF NULLIF(LTRIM(RTRIM(@Prompt)),N'') IS NULL OR ISJSON(@PartsJson)<>1 OR ISJSON(@CloMappingsJson)<>1 THROW 51031,'Prompt, parts JSON and mappings JSON are required.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 SELECT @VersionId,@NewQV,@Placement,COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement;
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_FreezeReviewVersion @VersionId,@ExamId,0;
    INSERT dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id) VALUES(@ReviewSubmissionId,@VersionId);
    INSERT dbo.AUDIT_EVENT(actor_user_id,delegation_id,entity_type,entity_key,action,before_data,after_data,occurred_at)
    VALUES(@ActorId,@DelegationId,'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),'DIRECTOR_EDIT',
        (SELECT @SourceVersion AS paper_version_id,@OldQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
        (SELECT @VersionId AS paper_version_id,@NewQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());
END;
SELECT @VersionId AS paper_version_id,@PaperItemId AS paper_item_id,@NewQV AS question_version_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',125); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ReviewPaper
@ActorId int,@SubmissionId int,@Stage nvarchar(40),@Decision nvarchar(40),@Feedback nvarchar(max)=NULL,@DelegationId int=NULL,@ReviewedVersionId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@VersionId int,@Dept int,@Status nvarchar(40),@RoleId int,@Setter int;
SELECT @PaperId=p.paper_id,@VersionId=s.paper_version_id,@Dept=o.lead_department_id,@Status=p.workflow_status FROM dbo.PAPER_SUBMISSION s JOIN dbo.PAPER_VERSION v ON v.paper_version_id=s.paper_version_id JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE s.submission_id=@SubmissionId;
IF @ReviewedVersionId IS NOT NULL SET @VersionId=@ReviewedVersionId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_REVIEW_VERSION WHERE submission_id=@SubmissionId AND paper_version_id=@VersionId)
    THROW 51040,'Version is outside this submission.',1;
IF @PaperId IS NULL OR EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@VersionId) THROW 51040,'Submission missing or not the latest version.',1;
IF @Stage NOT IN(N'HOD',N'DIRECTOR') OR @Decision NOT IN(N'APPROVED',N'CHANGES_REQUESTED') THROW 51040,'Invalid review stage/decision.',1;
IF (@Stage=N'HOD' AND @Status<>N'SUBMITTED') OR (@Stage=N'DIRECTOR' AND @Status NOT IN(N'SUBMITTED',N'HOD_REVIEWED')) THROW 51040,'Review is out of sequence or already decided.',1;
IF @Stage=N'HOD' BEGIN
 IF @DelegationId IS NOT NULL THROW 51040,'Director delegation does not authorize HOD review.',1;
 EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
 SELECT TOP(1) @RoleId=user_role_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'HOD' AND (department_id=@Dept OR department_id IS NULL) ORDER BY user_role_id;
END
ELSE BEGIN
 EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
END;
IF @Decision=N'CHANGES_REQUESTED' AND NULLIF(TRIM(@Feedback),N'') IS NULL THROW 51031,'Request Changes needs a reason.',1;
IF @Decision=N'APPROVED' AND EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.CLO_MAPPING m ON m.question_version_id=i.question_version_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND (ck.check_status IS NULL OR ck.check_status<>N'ALIGNED')) THROW 51040,'CLO checks are not all aligned.',1;
INSERT dbo.REVIEW(submission_id,reviewed_version_id,reviewer_user_id,reviewer_user_role_id,delegation_id,review_stage,decision,feedback,reviewed_at)
VALUES(@SubmissionId,@VersionId,@ActorId,@RoleId,@DelegationId,@Stage,@Decision,@Feedback,SYSUTCDATETIME());
DECLARE @ReviewId int=CONVERT(int,SCOPE_IDENTITY());
UPDATE dbo.PAPER SET workflow_status=CASE WHEN @Decision=N'CHANGES_REQUESTED' THEN N'CHANGES_REQUESTED' WHEN @Stage=N'HOD' THEN N'HOD_REVIEWED' ELSE N'APPROVED' END WHERE paper_id=@PaperId;
SELECT @Setter=setter_user_id FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND ended_at IS NULL;
INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,event_type,message_text,created_at) VALUES(@Setter,@PaperId,@Decision,CONCAT(@Stage,N': ',@Decision,N'. ',@Feedback),SYSUTCDATETIME());
INSERT dbo.AUDIT_EVENT(actor_user_id,delegation_id,entity_type,entity_key,action,occurred_at) VALUES(@ActorId,@DelegationId,N'REVIEW',CONVERT(nvarchar(200),@ReviewId),@Decision,SYSUTCDATETIME());
SELECT @ReviewId AS review_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',126); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetPaperVersions
@ActorId int,@PaperId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @Exam int=(SELECT course_exam_id FROM dbo.PAPER WHERE paper_id=@PaperId);
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT v.*,pv.created_by_user_id,pv.based_on_version_id,pv.revision_reason,s.submission_id,s.submitted_at FROM dbo.vw_PaperVersionSummary v JOIN dbo.PAPER_VERSION pv ON pv.paper_version_id=v.paper_version_id LEFT JOIN dbo.PAPER_REVIEW_VERSION link ON link.paper_version_id=v.paper_version_id LEFT JOIN dbo.PAPER_SUBMISSION s ON s.submission_id=link.submission_id WHERE v.paper_id=@PaperId ORDER BY v.revision_number DESC;
SELECT r.* FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id WHERE v.paper_id=@PaperId ORDER BY r.review_id;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',127); SET NOEXEC ON; END;
GO
COMMIT TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/007_ReviewWorkflow.sql',128); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: backend/008_ApprovedPrint.sql
   ===================================================================== */
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
   (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51000,'Unexpected Phase 8 database.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/008_ApprovedPrint.sql',129); SET NOEXEC ON; END;
GO
-- Approval se exact revision milti hai. Client paper version ya diagram path nahi chun sakta.
CREATE OR ALTER PROCEDURE dbo.usp_GetApprovedPrintContent @ActorId int,@ApprovalReviewId int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @version int,@exam int;
    SELECT @version=v.paper_version_id,@exam=p.course_exam_id
    FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id
    JOIN dbo.PAPER p ON p.paper_id=v.paper_id
    WHERE r.review_id=@ApprovalReviewId AND r.review_stage='DIRECTOR' AND r.decision='APPROVED'
      AND p.workflow_status IN ('APPROVED','RECEIVED') AND v.frozen_at IS NOT NULL;
    IF @version IS NULL THROW 51040,'Final approval required.',1;
    EXEC dbo.usp_RequireExamAccess @ActorId,@exam;
    SELECT e.course_code,e.course_title,e.session_name,e.exam_type,v.instructions,
        v.required_marks_snapshot AS marks,v.duration_minutes_snapshot AS minutes
    FROM dbo.vw_CourseExam e JOIN dbo.PAPER_VERSION v ON v.paper_version_id=@version WHERE e.course_exam_id=@exam;

    SELECT question_version_id,sort_order INTO #main FROM dbo.PAPER_ITEM
    WHERE paper_version_id=@version AND placement='MAIN';
    SELECT m.question_version_id,q.prompt_text FROM #main m
    JOIN dbo.QUESTION_VERSION q ON q.question_version_id=m.question_version_id ORDER BY m.sort_order;
    SELECT part.question_version_id,part.question_part_id,part.parent_part_id,part.part_label,part.part_text,part.marks
    FROM #main m JOIN dbo.QUESTION_PART part ON part.question_version_id=m.question_version_id
    ORDER BY m.sort_order,part.part_order;
    SELECT a.question_version_id,a.question_part_id,f.storage_key,f.checksum
    FROM #main m JOIN dbo.QUESTION_ATTACHMENT a ON a.question_version_id=m.question_version_id
    JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id ORDER BY m.sort_order,a.display_order,a.attachment_id;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/008_ApprovedPrint.sql',130); SET NOEXEC ON; END;
GO
-- Private file ka metadata aur print event aik transaction mein record hotay hain.
CREATE OR ALTER PROCEDURE dbo.usp_RecordPrintExport
    @ActorId int,@ApprovalReviewId int,@FileId int=NULL,@StorageKey nvarchar(256)=NULL,@Checksum varchar(64)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>0 THROW 51000,'Call without an outer transaction.',1;
    BEGIN TRANSACTION;
    BEGIN TRY
        DECLARE @exam int,@export int;
        SELECT @exam=p.course_exam_id FROM dbo.REVIEW r
        JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id
        JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id
        WHERE r.review_id=@ApprovalReviewId AND r.review_stage='DIRECTOR' AND r.decision='APPROVED'
          AND p.workflow_status IN ('APPROVED','RECEIVED') AND v.frozen_at IS NOT NULL;
        IF @exam IS NULL THROW 51040,'Final approval required.',1;
        EXEC dbo.usp_RequireExamAccess @ActorId,@exam;
        IF @StorageKey IS NOT NULL
        BEGIN
            IF @FileId IS NOT NULL OR LEN(@StorageKey)<>32 OR @StorageKey LIKE '%[^0-9a-f]%' OR @Checksum IS NULL OR LEN(@Checksum)<>64 OR @Checksum LIKE '%[^0-9A-F]%' THROW 51040,'Invalid generated PDF.',1;
            INSERT dbo.FILE_ASSET(uploaded_by_user_id,storage_key,original_name,mime_type,checksum,created_at)
            VALUES(@ActorId,@StorageKey,CONCAT('exam-',@ApprovalReviewId,'.pdf'),'application/pdf',
                @Checksum,SYSUTCDATETIME());
            SET @FileId=CONVERT(int,SCOPE_IDENTITY());
        END;
        IF NOT EXISTS(SELECT 1 FROM dbo.FILE_ASSET WHERE file_asset_id=@FileId AND uploaded_by_user_id=@ActorId AND mime_type='application/pdf')
            THROW 51040,'Register your generated PDF first.',1;
        INSERT dbo.PRINT_EXPORT(approval_review_id,requested_by_user_id,file_asset_id,generated_at)
        VALUES(@ApprovalReviewId,@ActorId,@FileId,SYSUTCDATETIME());
        SET @export=CONVERT(int,SCOPE_IDENTITY());

        COMMIT TRANSACTION;
        SELECT @export AS print_export_id;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/008_ApprovedPrint.sql',131); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetPrintExport @ActorId int,@ApprovalReviewId int,@ExportId int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @exam int;
    SELECT @exam=p.course_exam_id FROM dbo.PRINT_EXPORT e JOIN dbo.REVIEW r ON r.review_id=e.approval_review_id
    JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id
    WHERE e.print_export_id=@ExportId AND r.review_id=@ApprovalReviewId AND r.review_stage='DIRECTOR' AND r.decision='APPROVED';
    EXEC dbo.usp_RequireExamAccess @ActorId,@exam;
    SELECT f.storage_key,f.checksum FROM dbo.PRINT_EXPORT e JOIN dbo.FILE_ASSET f ON f.file_asset_id=e.file_asset_id
    WHERE e.print_export_id=@ExportId AND e.approval_review_id=@ApprovalReviewId AND f.mime_type='application/pdf';
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/008_ApprovedPrint.sql',132); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetPrintExport TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_GetApprovedPrintContent TO biit_api_executor;
COMMIT TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'backend/008_ApprovedPrint.sql',133); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 010_ReviewTracking.sql
   ===================================================================== */
-- Run in SQLCMD mode on the intended Phase 8+ database, using -d and -v TargetDatabase.
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
   (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51300,'Wrong target database.',1;
IF OBJECT_ID('dbo.PAPER_REVIEW_VERSION','U') IS NULL OR
   OBJECT_ID('dbo.usp_GetApprovedPrintContent','P') IS NULL OR DATABASE_PRINCIPAL_ID('biit_api_executor') IS NULL
    THROW 51300,'Install Phase 7, Phase 8 and baseline permissions first.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',134); SET NOEXEC ON; END;
GO
IF OBJECT_ID('dbo.QUESTION_REVIEW_VIEW','U') IS NULL
CREATE TABLE dbo.QUESTION_REVIEW_VIEW (
    paper_item_id int NOT NULL REFERENCES dbo.PAPER_ITEM(paper_item_id),
    reviewer_user_id int NOT NULL REFERENCES dbo.APP_USER(user_id),
    first_viewed_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    PRIMARY KEY(paper_item_id,reviewer_user_id)
);
-- Each paper item already belongs to one exact paper version.
IF COL_LENGTH('dbo.COMMENT','resolved_at') IS NULL
BEGIN
    ALTER TABLE dbo.COMMENT ADD resolved_at datetime2(3) NULL,
        resolved_by_user_id int NULL REFERENCES dbo.APP_USER(user_id);
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',135); SET NOEXEC ON; END;
GO
IF OBJECT_ID('dbo.CK_Comment_Resolution','C') IS NULL
ALTER TABLE dbo.COMMENT ADD CONSTRAINT CK_Comment_Resolution CHECK (
    (resolved_at IS NULL AND resolved_by_user_id IS NULL) OR
    (resolved_at IS NOT NULL AND resolved_by_user_id IS NOT NULL
     AND resolved_by_user_id=author_user_id AND target_type=N'QUESTION' AND parent_comment_id IS NULL)
);
IF OBJECT_ID('dbo.PAPER_DEADLINE_EXTENSION','U') IS NULL
CREATE TABLE dbo.PAPER_DEADLINE_EXTENSION (
    extension_id int IDENTITY PRIMARY KEY,
    assignment_id int NOT NULL REFERENCES dbo.PAPER_ASSIGNMENT(assignment_id),
    previous_due_at datetime2(0) NOT NULL,
    new_due_at datetime2(0) NOT NULL,
    reason nvarchar(500) NOT NULL,
    changed_by_user_id int NOT NULL REFERENCES dbo.APP_USER(user_id),
    delegation_id int NULL REFERENCES dbo.DIRECTOR_DELEGATION(delegation_id),
    changed_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CHECK(new_due_at>previous_due_at AND LEN(TRIM(reason))>0)
);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',136); SET NOEXEC ON; END;
GO
-- Internal gate. HOD is scoped to the lead department. Acting Director supplies delegation ID.
CREATE OR ALTER PROCEDURE dbo.usp_RequireQuestionReviewer
    @ActorId int,@VersionId int,@DelegationId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @DepartmentId int,@RoleId int;
    SELECT @DepartmentId=e.lead_department_id FROM dbo.PAPER_REVIEW_VERSION rv
    JOIN dbo.PAPER_VERSION v ON v.paper_version_id=rv.paper_version_id
    JOIN dbo.PAPER p ON p.paper_id=v.paper_id
    JOIN dbo.vw_CourseExam e ON e.course_exam_id=p.course_exam_id
    WHERE rv.paper_version_id=@VersionId;
    IF @DepartmentId IS NULL THROW 51301,'Select a submitted review version.',1;
    IF @DelegationId IS NULL AND EXISTS (
        SELECT 1 FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code='HOD'
        AND (department_id=@DepartmentId OR department_id IS NULL)
    ) RETURN;
    EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',137); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_MarkQuestionViewed
    @ActorId int,@VersionId int,@ItemId int,@DelegationId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- Checked before XACT_ABORT so a caller-owned transaction is never rolled back here.
    IF @@TRANCOUNT<>0 THROW 51300,'Call without outer transaction.',1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_RequireQuestionReviewer @ActorId,@VersionId,@DelegationId;
        -- Trashed questions are not part of the reviewed paper.
        IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_item_id=@ItemId AND paper_version_id=@VersionId AND placement<>N'TRASH')
            THROW 51301,'Question is outside this version.',1;
        IF NOT EXISTS(SELECT 1 FROM dbo.QUESTION_REVIEW_VIEW WITH(UPDLOCK,HOLDLOCK)
                      WHERE paper_item_id=@ItemId AND reviewer_user_id=@ActorId)
            INSERT dbo.QUESTION_REVIEW_VIEW(paper_item_id,reviewer_user_id) VALUES(@ItemId,@ActorId);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
    SELECT first_viewed_at FROM dbo.QUESTION_REVIEW_VIEW WHERE paper_item_id=@ItemId AND reviewer_user_id=@ActorId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',138); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ResolveQuestionFeedback
    @ActorId int,@VersionId int,@CommentId int,@DelegationId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT<>0 THROW 51300,'Call without outer transaction.',1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_RequireQuestionReviewer @ActorId,@VersionId,@DelegationId;
        -- Only the reviewer who opened the formal feedback may resolve it.
        IF NOT EXISTS(SELECT 1 FROM dbo.COMMENT WITH(UPDLOCK,HOLDLOCK)
            WHERE comment_id=@CommentId AND author_user_id=@ActorId AND paper_version_id=@VersionId
                AND target_type='QUESTION' AND parent_comment_id IS NULL)
            THROW 51302,'Select your own question feedback on this version.',1;
        UPDATE dbo.COMMENT SET resolved_at=SYSUTCDATETIME(),resolved_by_user_id=@ActorId
        WHERE comment_id=@CommentId AND resolved_at IS NULL;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
    SELECT resolved_at,resolved_by_user_id FROM dbo.COMMENT WHERE comment_id=@CommentId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',139); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetQuestionReviewStatus
    @ActorId int,@VersionId int,@DelegationId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.usp_RequireQuestionReviewer @ActorId,@VersionId,@DelegationId;
    -- Trashed questions stay out of the reviewer's list and feedback.
    SELECT i.paper_item_id,i.question_version_id,r.first_viewed_at
    FROM dbo.PAPER_ITEM i LEFT JOIN dbo.QUESTION_REVIEW_VIEW r
        ON r.paper_item_id=i.paper_item_id AND r.reviewer_user_id=@ActorId
    WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH' ORDER BY i.placement,i.sort_order;
    SELECT c.comment_id,c.paper_item_id,c.author_user_id,c.comment_text,c.resolved_at,c.resolved_by_user_id
    FROM dbo.COMMENT c JOIN dbo.PAPER_ITEM i ON i.paper_item_id=c.paper_item_id AND i.placement<>N'TRASH'
    WHERE c.paper_version_id=@VersionId AND c.target_type='QUESTION' AND c.parent_comment_id IS NULL
    ORDER BY c.comment_id;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',140); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ExtendPaperDeadline
    @ActorId int,@AssignmentId int,@ExpectedDueAt datetime2(0),@NewDueAt datetime2(0),
    @Reason nvarchar(max),@DelegationId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT<>0 THROW 51300,'Call without outer transaction.',1;
    SET XACT_ABORT ON;
    SET @Reason=TRIM(@Reason);
    IF NULLIF(@Reason,N'') IS NULL OR DATALENGTH(@Reason)>1000 THROW 51303,'Provide a reason of up to 500 characters.',1;
    DECLARE @RoleId int,@PaperId int,@SetterId int,@OldDue datetime2(0),@ExtensionId int;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
        SELECT @PaperId=a.paper_id,@SetterId=a.setter_user_id,@OldDue=a.due_at
        FROM dbo.PAPER_ASSIGNMENT a WITH(UPDLOCK,HOLDLOCK)
        JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=a.paper_id
        WHERE a.assignment_id=@AssignmentId AND a.ended_at IS NULL AND p.deleted_at IS NULL
            AND p.workflow_status IN('ASSIGNED','DRAFT','CHANGES_REQUESTED');
        IF @OldDue IS NULL OR @ExpectedDueAt IS NULL OR @ExpectedDueAt<>@OldDue
            THROW 51303,'Assignment changed or paper is no longer pending. Refresh first.',1;
        IF @NewDueAt IS NULL OR @NewDueAt<=@OldDue OR @NewDueAt<=SYSUTCDATETIME()
            THROW 51303,'Choose a future deadline later than the current deadline.',1;
        UPDATE dbo.PAPER_ASSIGNMENT SET due_at=@NewDueAt WHERE assignment_id=@AssignmentId;
        INSERT dbo.PAPER_DEADLINE_EXTENSION(assignment_id,previous_due_at,new_due_at,reason,changed_by_user_id,delegation_id)
            VALUES(@AssignmentId,@OldDue,@NewDueAt,@Reason,@ActorId,@DelegationId);
        SET @ExtensionId=CONVERT(int,SCOPE_IDENTITY());
        INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,delegation_id,event_type,message_text,created_at)
            VALUES(@SetterId,@PaperId,@DelegationId,'DEADLINE_EXTENDED',
                CONCAT(N'Paper deadline extended to ',CONVERT(nvarchar(19),@NewDueAt,120),N' UTC. ',@Reason),SYSUTCDATETIME());
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
    SELECT @ExtensionId AS extension_id,@NewDueAt AS due_at;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',141); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetPaperDeadlineHistory @ActorId int,@PaperId int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ExamId int=(SELECT course_exam_id FROM dbo.PAPER WHERE paper_id=@PaperId);
    EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
    SELECT h.*,a.setter_user_id FROM dbo.PAPER_DEADLINE_EXTENSION h
    JOIN dbo.PAPER_ASSIGNMENT a ON a.assignment_id=h.assignment_id
    WHERE a.paper_id=@PaperId ORDER BY h.extension_id DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',142); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_MarkQuestionViewed TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_ResolveQuestionFeedback TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_GetQuestionReviewStatus TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_ExtendPaperDeadline TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_GetPaperDeadlineHistory TO biit_api_executor;
COMMIT;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'010_ReviewTracking.sql',143); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 011_ExamWorkflow.sql
   ===================================================================== */
IF DB_NAME()<>N'BIIT_FYP_PaperSetting' OR (DB_NAME()<>N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51400,'Check the target database.',1;
IF OBJECT_ID('dbo.PAPER_DEADLINE_EXTENSION','U') IS NULL THROW 51400,'Install migration 010 first.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',144); SET NOEXEC ON; END;
GO
IF OBJECT_ID('dbo.CK_PAPER_ASSIGNMENT_1','C') IS NOT NULL ALTER TABLE dbo.PAPER_ASSIGNMENT DROP CONSTRAINT CK_PAPER_ASSIGNMENT_1;
IF COLUMNPROPERTY(OBJECT_ID('dbo.PAPER_ASSIGNMENT'),'due_at','AllowsNull')=0
    ALTER TABLE dbo.PAPER_ASSIGNMENT ALTER COLUMN due_at datetime2(0) NULL;
IF OBJECT_ID('dbo.TEACHER_EXAM_CLO','U') IS NULL
CREATE TABLE dbo.TEACHER_EXAM_CLO(
    course_exam_id int NOT NULL REFERENCES dbo.COURSE_EXAM(course_exam_id),
    teacher_user_id int NOT NULL REFERENCES dbo.APP_USER(user_id),
    clo_id int NOT NULL REFERENCES dbo.CLO(clo_id),
    selected_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    PRIMARY KEY(course_exam_id,teacher_user_id,clo_id)
);
IF OBJECT_ID('dbo.DEADLINE_REMINDER','U') IS NULL
CREATE TABLE dbo.DEADLINE_REMINDER(
    assignment_id int NOT NULL REFERENCES dbo.PAPER_ASSIGNMENT(assignment_id),
    due_at datetime2(0) NOT NULL,
    sent_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    PRIMARY KEY(assignment_id,due_at)
);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',145); SET NOEXEC ON; END;
GO
CREATE OR ALTER VIEW dbo.vw_ExamDeadline AS
SELECT d.exam_cycle_id,d.datesheet_id,
    DATEADD(day,-2,CONVERT(datetime2(0),MIN(DATEADD(second,DATEDIFF(second,CONVERT(time,'00:00'),s.start_time),
       CONVERT(datetime2(0),s.exam_date))) AT TIME ZONE 'Pakistan Standard Time' AT TIME ZONE 'UTC')) AS due_at
FROM dbo.DATESHEET d JOIN dbo.EXAM_SCHEDULE s ON s.datesheet_id=d.datesheet_id
WHERE d.status='PUBLISHED' GROUP BY d.exam_cycle_id,d.datesheet_id;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',146); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RequireCurrentExam @ExamId int
AS
BEGIN
    IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_EXAM e JOIN dbo.SYSTEM_SETTINGS s WITH(HOLDLOCK)
        ON s.active_exam_cycle_id=e.exam_cycle_id WHERE e.course_exam_id=@ExamId)
        THROW 51030,'Paper preparation opens when Data Cell publishes this exam datesheet.',1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',147); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ProposeExamCLOs @ActorId int,@ExamId int,@Ids nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    -- Checked before XACT_ABORT so a caller-owned transaction is never rolled back here.
    IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @Outline int;
        SELECT @Outline=e.outline_id FROM dbo.vw_CourseExam e JOIN dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK)
          ON ce.course_exam_id=e.course_exam_id WHERE e.course_exam_id=@ExamId AND ce.scope_locked_at IS NULL;
        EXEC dbo.usp_RequireRole @ActorId,'TEACHER';
        IF @Outline IS NULL OR NOT EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId AND teacher_user_id=@ActorId)
            THROW 51001,'Only this course teacher can propose outcomes before drafting.',1;
        IF ISJSON(@Ids,ARRAY)<>1 OR @Ids IS NULL THROW 51010,'Supply an array of CLO IDs.',1;
        IF NOT EXISTS(SELECT 1 FROM OPENJSON(@Ids)) OR EXISTS(SELECT 1 FROM OPENJSON(@Ids) i
            WHERE i.type<>2 OR NOT EXISTS(SELECT 1 FROM dbo.CLO WHERE outline_id=@Outline AND clo_id=TRY_CONVERT(int,i.value)))
            THROW 51010,'Select outcomes from this course outline.',1;
        DELETE dbo.TEACHER_EXAM_CLO WHERE course_exam_id=@ExamId AND teacher_user_id=@ActorId;
        INSERT dbo.TEACHER_EXAM_CLO(course_exam_id,teacher_user_id,clo_id)
            SELECT DISTINCT @ExamId,@ActorId,CONVERT(int,value) FROM OPENJSON(@Ids);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',148); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetSetterChoices @ActorId int,@ExamId int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Dept int=(SELECT lead_department_id FROM dbo.vw_CourseExam WHERE course_exam_id=@ExamId);
    IF @Dept IS NULL THROW 51010,'Course exam missing.',1;
    EXEC dbo.usp_RequireRole @ActorId,'HOD',@Dept;
    DECLARE @Default int;
    SELECT @Default=CASE WHEN COUNT(DISTINCT teacher_user_id)=1 THEN MIN(teacher_user_id) END
    FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId AND
        (UPPER(TRIM(section_name))='A' OR UPPER(TRIM(section_name)) LIKE '%[0-9]A' OR UPPER(TRIM(section_name)) LIKE '%[- ]A');
    SELECT DISTINCT teacher_user_id,full_name,section_name,CONVERT(bit,CASE WHEN teacher_user_id=@Default THEN 1 ELSE 0 END) AS is_default
    FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId ORDER BY section_name;
    SELECT c.clo_id,c.clo_code,c.clo_statement,t.teacher_user_id,ec.exam_clo_id
    FROM dbo.vw_CourseExam e JOIN dbo.CLO c ON c.outline_id=e.outline_id
    LEFT JOIN dbo.TEACHER_EXAM_CLO t ON t.course_exam_id=e.course_exam_id AND t.clo_id=c.clo_id
    LEFT JOIN dbo.EXAM_CLO ec ON ec.course_exam_id=e.course_exam_id AND ec.clo_id=c.clo_id
    WHERE e.course_exam_id=@ExamId ORDER BY c.clo_code;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',149); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SendDueReminders AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
    SET XACT_ABORT ON;
    DECLARE @Now datetime2(0)=SYSUTCDATETIME();
    DECLARE @Jobs TABLE(assignment_id int PRIMARY KEY,due_at datetime2(0));
    BEGIN TRY
        BEGIN TRANSACTION;
        INSERT dbo.DEADLINE_REMINDER(assignment_id,due_at)
          OUTPUT inserted.assignment_id,inserted.due_at INTO @Jobs
          SELECT a.assignment_id,a.due_at FROM dbo.PAPER_ASSIGNMENT a WITH(UPDLOCK,HOLDLOCK)
          JOIN dbo.PAPER p ON p.paper_id=a.paper_id JOIN dbo.COURSE_EXAM e ON e.course_exam_id=p.course_exam_id
          JOIN dbo.SYSTEM_SETTINGS s ON s.active_exam_cycle_id=e.exam_cycle_id
          WHERE a.ended_at IS NULL AND p.deleted_at IS NULL AND p.workflow_status IN('ASSIGNED','DRAFT','CHANGES_REQUESTED')
            AND a.due_at>@Now AND a.due_at<=DATEADD(day,2,@Now)
            AND NOT EXISTS(SELECT 1 FROM dbo.DEADLINE_REMINDER r WITH(UPDLOCK,HOLDLOCK) WHERE r.assignment_id=a.assignment_id AND r.due_at=a.due_at);
        INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,event_type,message_text,created_at)
          SELECT a.setter_user_id,a.paper_id,'DUE_REMINDER',CONCAT(e.course_code,': submit by ',CONVERT(char(16),j.due_at,120),' UTC.'),@Now
          FROM @Jobs j JOIN dbo.PAPER_ASSIGNMENT a ON a.assignment_id=j.assignment_id
          JOIN dbo.PAPER p ON p.paper_id=a.paper_id JOIN dbo.vw_CourseExam e ON e.course_exam_id=p.course_exam_id;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',150); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RemindPaperSetter @ActorId int,@PaperId int,@DelegationId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        DECLARE @RoleId int;
        EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
        INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,delegation_id,event_type,message_text,created_at)
          SELECT a.setter_user_id,p.paper_id,@DelegationId,'SETTER_REMINDER',CONCAT('Please submit the ',ce.course_code,' ',ce.exam_type,' paper.'),SYSUTCDATETIME()
          FROM dbo.PAPER_ASSIGNMENT a WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=a.paper_id JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=p.course_exam_id
          WHERE p.paper_id=@PaperId AND a.ended_at IS NULL AND p.deleted_at IS NULL AND p.workflow_status IN('ASSIGNED','DRAFT','CHANGES_REQUESTED');
        -- 51010 is what the API's WriteAsync maps to 409 Conflict (51030 surfaced as HTTP 500).
        IF @@ROWCOUNT=0 THROW 51010,'No pending setter assignment for this paper.',1;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',151); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_PublishDatesheet
@ActorId int,@DatesheetId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
DECLARE @Cycle int,@Previous int,@Status nvarchar(20);
SELECT @Previous=active_datesheet_id FROM dbo.SYSTEM_SETTINGS WITH(UPDLOCK,HOLDLOCK) WHERE settings_id=1;
SELECT @Cycle=exam_cycle_id,@Status=status FROM dbo.DATESHEET WITH(UPDLOCK,HOLDLOCK) WHERE datesheet_id=@DatesheetId;
IF @Cycle IS NULL OR @Status<>N'DRAFT' THROW 51021,'Select an unpublished draft.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE WHERE datesheet_id=@DatesheetId) OR EXISTS(SELECT 1 FROM dbo.COURSE_EXAM ce WHERE ce.exam_cycle_id=@Cycle AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE s WHERE s.datesheet_id=@DatesheetId AND s.course_exam_id=ce.course_exam_id)) THROW 51021,'All configured courses must have valid schedule entries.',1;
UPDATE dbo.DATESHEET SET status=N'SUPERSEDED' WHERE exam_cycle_id=@Cycle AND status=N'PUBLISHED';
UPDATE dbo.DATESHEET SET status=N'PUBLISHED',published_by_user_id=@ActorId,published_at=SYSUTCDATETIME() WHERE datesheet_id=@DatesheetId;
UPDATE dbo.SYSTEM_SETTINGS SET active_exam_cycle_id=@Cycle,active_datesheet_id=@DatesheetId,updated_by_user_id=@ActorId,updated_at=SYSUTCDATETIME() WHERE settings_id=1;
INSERT dbo.AUDIT_EVENT(actor_user_id,entity_type,entity_key,action,after_data,occurred_at)
VALUES(@ActorId,N'DATESHEET',CONVERT(nvarchar(200),@DatesheetId),N'PUBLISH_AND_SET_CURRENT',(SELECT @Cycle AS exam_cycle_id,@Previous AS previous_datesheet_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());
UPDATE a SET due_at=d.due_at
FROM dbo.PAPER_ASSIGNMENT a JOIN dbo.PAPER p ON p.paper_id=a.paper_id
JOIN dbo.COURSE_EXAM e ON e.course_exam_id=p.course_exam_id JOIN dbo.vw_ExamDeadline d ON d.exam_cycle_id=e.exam_cycle_id
WHERE a.ended_at IS NULL AND p.workflow_status IN('ASSIGNED','DRAFT','CHANGES_REQUESTED')
AND NOT EXISTS(SELECT 1 FROM dbo.PAPER_DEADLINE_EXTENSION h JOIN dbo.PAPER_ASSIGNMENT prior ON prior.assignment_id=h.assignment_id WHERE prior.paper_id=a.paper_id) AND d.datesheet_id=@DatesheetId;
SELECT * FROM dbo.vw_CurrentExam;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',152); SET NOEXEC ON; END;
GO
UPDATE a SET due_at=d.due_at
FROM dbo.PAPER_ASSIGNMENT a JOIN dbo.PAPER p ON p.paper_id=a.paper_id
JOIN dbo.COURSE_EXAM e ON e.course_exam_id=p.course_exam_id JOIN dbo.vw_ExamDeadline d ON d.exam_cycle_id=e.exam_cycle_id
WHERE a.ended_at IS NULL AND p.workflow_status IN('ASSIGNED','DRAFT','CHANGES_REQUESTED')
AND NOT EXISTS(SELECT 1 FROM dbo.PAPER_DEADLINE_EXTENSION h JOIN dbo.PAPER_ASSIGNMENT prior ON prior.assignment_id=h.assignment_id WHERE prior.paper_id=a.paper_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',153); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_AssignPaperSetter
@ActorId int,@ExamId int,@TeacherId int,@DueAt datetime2(0)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int,@PaperId int,@Locked datetime2(0);
SELECT @Dept=o.lead_department_id,@Locked=ce.scope_locked_at FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id WHERE ce.course_exam_id=@ExamId;
IF @Dept IS NULL THROW 51030,'Exam missing.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
EXEC dbo.usp_RequireRole @TeacherId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@ExamId AND teacher_user_id=@TeacherId) THROW 51030,'Setter must teach this course.',1;
SELECT @PaperId=paper_id FROM dbo.PAPER WITH(UPDLOCK,HOLDLOCK) WHERE course_exam_id=@ExamId;
IF @PaperId IS NULL BEGIN
 INSERT dbo.PAPER(course_exam_id,workflow_status) VALUES(@ExamId,N'ASSIGNED'); SET @PaperId=CONVERT(int,SCOPE_IDENTITY());
END;
IF EXISTS(SELECT 1 FROM dbo.PAPER WHERE paper_id=@PaperId AND workflow_status IN(N'SUBMITTED',N'HOD_REVIEWED',N'APPROVED',N'RECEIVED',N'ARCHIVED')) THROW 51030,'Cannot reassign a paper in review or finalized.',1;
SET @DueAt=(SELECT d.due_at FROM dbo.COURSE_EXAM e JOIN dbo.vw_ExamDeadline d ON d.exam_cycle_id=e.exam_cycle_id WHERE e.course_exam_id=@ExamId);
SELECT TOP(1) @DueAt=h.new_due_at FROM dbo.PAPER_DEADLINE_EXTENSION h JOIN dbo.PAPER_ASSIGNMENT prior ON prior.assignment_id=h.assignment_id
WHERE prior.paper_id=@PaperId ORDER BY h.extension_id DESC;
UPDATE dbo.PAPER_ASSIGNMENT SET ended_at=SYSUTCDATETIME() WHERE paper_id=@PaperId AND ended_at IS NULL;
DECLARE @RoleId int=(SELECT TOP(1) user_role_id FROM dbo.vw_ActiveUserRole WHERE user_id=@ActorId AND role_code=N'HOD' AND (department_id=@Dept OR department_id IS NULL) ORDER BY user_role_id);
INSERT dbo.PAPER_ASSIGNMENT(paper_id,setter_user_id,assigned_by_user_role_id,assigned_at,due_at) VALUES(@PaperId,@TeacherId,@RoleId,SYSUTCDATETIME(),@DueAt);
INSERT dbo.PAPER_PARTICIPANT(paper_id,teacher_user_id,joined_at)
SELECT DISTINCT @PaperId,r.teacher_user_id,SYSUTCDATETIME() FROM dbo.vw_RequiredCoverage r WHERE r.course_exam_id=@ExamId AND NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT pp WHERE pp.paper_id=@PaperId AND pp.teacher_user_id=r.teacher_user_id);
INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,event_type,message_text,created_at) VALUES(@TeacherId,@PaperId,N'PAPER_ASSIGNED',N'You have been assigned to set the paper.',SYSUTCDATETIME());
SELECT @PaperId AS paper_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',154); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_StartPaperRevision
@ActorId int,@PaperId int,@Reason nvarchar(500)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @ExamId int,@Status nvarchar(40),@Previous int,@Revision int,@New int;
SELECT @ExamId=course_exam_id,@Status=workflow_status FROM dbo.PAPER WITH(UPDLOCK,HOLDLOCK) WHERE paper_id=@PaperId AND deleted_at IS NULL;
IF @ExamId IS NULL OR @Status NOT IN(N'ASSIGNED',N'DRAFT',N'CHANGES_REQUESTED') THROW 51030,'Paper cannot start a revision in this state.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) THROW 51030,'Only the setter can start a revision.',1;
EXEC dbo.usp_RequireCurrentExam @ExamId;
IF EXISTS(SELECT 1 FROM dbo.COURSE_EXAM WITH(UPDLOCK,HOLDLOCK) WHERE course_exam_id=@ExamId AND scope_locked_at IS NULL)
BEGIN
 IF NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE course_exam_id=@ExamId) THROW 51030,'HOD must approve term CLOs first.',1;
 INSERT dbo.EXAM_COMMON_TOPIC(course_exam_id,topic_id) SELECT @ExamId,topic_id FROM dbo.vw_ComputedCommonTopic WHERE course_exam_id=@ExamId;
 IF @@ROWCOUNT=0 THROW 51030,'All sections must submit coverage and share at least one topic.',1;
 UPDATE dbo.COURSE_EXAM SET scope_locked_at=SYSUTCDATETIME() WHERE course_exam_id=@ExamId;
END;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND frozen_at IS NULL) THROW 51030,'An editable draft already exists; open it.',1;
SELECT TOP(1) @Previous=paper_version_id,@Revision=revision_number FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId ORDER BY revision_number DESC;
INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
SELECT @PaperId,COALESCE(@Revision,0)+1,@Previous,@ActorId,SYSUTCDATETIME(),@Reason,
 (SELECT instructions FROM dbo.PAPER_VERSION WHERE paper_version_id=@Previous),N'DRAFT',required_marks,duration_minutes FROM dbo.COURSE_EXAM WHERE course_exam_id=@ExamId;
SET @New=CONVERT(int,SCOPE_IDENTITY());
INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
SELECT @New,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@Previous;
UPDATE dbo.PAPER SET workflow_status=N'DRAFT' WHERE paper_id=@PaperId;
SELECT * FROM dbo.vw_PaperVersionSummary WHERE paper_version_id=@New;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',155); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_LockCommonTopics @ActorId int,@ExamId int AS
BEGIN
 SET NOCOUNT ON;
 EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
 SELECT topic_id,topic_title FROM dbo.vw_ComputedCommonTopic WHERE course_exam_id=@ExamId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',156); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RequireDraftSetter
@ActorId int, @VersionId int, @ExpectedRowVersion binary(8)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @PaperId int,@Frozen datetime2(0),@Actual binary(8);
SELECT @PaperId=paper_id,@Frozen=frozen_at,@Actual=row_version FROM dbo.PAPER_VERSION WITH(UPDLOCK,HOLDLOCK) WHERE paper_version_id=@VersionId;
DECLARE @CurrentExam int=(SELECT course_exam_id FROM dbo.PAPER WHERE paper_id=@PaperId);
EXEC dbo.usp_RequireCurrentExam @CurrentExam;
IF @PaperId IS NULL OR @Frozen IS NOT NULL THROW 51003, 'Version missing or frozen; create a new revision.', 1;
IF @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51004, 'Workspace changed. Reload and retry.', 1;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL)
 THROW 51005, 'Only the assigned setter can finalize or reorganize the draft.', 1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@VersionId)
 THROW 51006, 'Only the latest draft may be edited.', 1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',157); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SaveQuestion
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Prompt nvarchar(max),@Difficulty nvarchar(40),
@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max),@PaperItemId int=NULL,@Placement nvarchar(40)=N'EXTRA',@ReviewSubmissionId int=NULL,@EditReason nvarchar(500)=NULL,@DelegationId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@ExamId int,@Actual binary(8),@Frozen datetime2(0),@QId int,@OldQV int,@NewQV int,@Revision int,@IsSetter bit=0;
DECLARE @SourceVersion int=@VersionId,@SourceQuestion int,@RoleId int;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
    SELECT @PaperId=p.paper_id,@ExamId=p.course_exam_id FROM dbo.PAPER_REVIEW_VERSION link
    JOIN dbo.PAPER_VERSION v ON v.paper_version_id=link.paper_version_id
    JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id
    WHERE link.submission_id=@ReviewSubmissionId AND link.paper_version_id=@SourceVersion
      AND v.frozen_at IS NOT NULL AND v.row_version=@ExpectedRowVersion
      AND p.workflow_status IN ('SUBMITTED','HOD_REVIEWED');
    IF @PaperId IS NULL OR EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@SourceVersion)
        THROW 51040,'Review revision is stale or closed.',1;
    IF NULLIF(TRIM(@EditReason),'') IS NULL THROW 51031,'Explain the revision.',1;
    SELECT @SourceQuestion=question_version_id FROM dbo.PAPER_ITEM
    WHERE paper_version_id=@SourceVersion AND paper_item_id=@PaperItemId;
    IF @SourceQuestion IS NULL THROW 51031,'Select an item from the reviewed version.',1;
    INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,
        revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
    SELECT paper_id,revision_number+1,@SourceVersion,@ActorId,SYSUTCDATETIME(),@EditReason,instructions,
        'DRAFT',required_marks_snapshot,duration_minutes_snapshot FROM dbo.PAPER_VERSION WHERE paper_version_id=@SourceVersion;
    SET @VersionId=CONVERT(int,SCOPE_IDENTITY());
    INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
    SELECT @VersionId,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@SourceVersion;
    SELECT @PaperItemId=paper_item_id FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@SourceQuestion;
    SET @IsSetter=1; -- Is branch mein sirf tasdeeq shuda Director copied item edit karta hai.
END
ELSE
BEGIN
SELECT @PaperId=v.paper_id,@ExamId=p.course_exam_id,@Actual=v.row_version,@Frozen=v.frozen_at FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF @PaperId IS NULL OR @Frozen IS NOT NULL OR @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51031,'Draft missing, frozen or stale. Reload.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND revision_number>(SELECT revision_number FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId)) THROW 51031,'Only latest draft is editable.',1;
EXEC dbo.usp_RequireCurrentExam @ExamId;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT WHERE paper_id=@PaperId AND teacher_user_id=@ActorId AND left_at IS NULL) THROW 51031,'Not a paper contributor.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) SET @IsSetter=1;
IF @IsSetter=0 AND @Placement<>N'EXTRA' THROW 51031,'Contributors add extra questions; setter selects MAIN questions.',1;
END;
IF @PaperItemId IS NOT NULL BEGIN
 SELECT @QId=qv.question_id,@OldQV=qv.question_version_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id
 WHERE i.paper_item_id=@PaperItemId AND i.paper_version_id=@VersionId AND (@IsSetter=1 OR (q.author_user_id=@ActorId AND i.placement=N'EXTRA'));
 IF @QId IS NULL THROW 51031,'Question not found or cannot be edited by you.',1;
END;
IF NULLIF(LTRIM(RTRIM(@Prompt)),N'') IS NULL OR ISJSON(@PartsJson)<>1 OR ISJSON(@CloMappingsJson)<>1 THROW 51031,'Prompt, parts JSON and mappings JSON are required.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 SELECT @VersionId,@NewQV,@Placement,COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement;
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_FreezeReviewVersion @VersionId,@ExamId,0;
    INSERT dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id) VALUES(@ReviewSubmissionId,@VersionId);
    INSERT dbo.AUDIT_EVENT(actor_user_id,delegation_id,entity_type,entity_key,action,before_data,after_data,occurred_at)
    VALUES(@ActorId,@DelegationId,'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),'DIRECTOR_EDIT',
        (SELECT @SourceVersion AS paper_version_id,@OldQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
        (SELECT @VersionId AS paper_version_id,@NewQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());
END;
SELECT @VersionId AS paper_version_id,@PaperItemId AS paper_item_id,@NewQV AS question_version_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',158); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RunExactSimilarity
@ActorId int,@VersionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Exam int,@Course int,@SessionStart date,@RunId int,@Total int,@Hash nvarchar(256);
SELECT @Exam=p.course_exam_id,@Course=o.course_id,@SessionStart=s.starts_on,@Hash=v.content_hash FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id WHERE v.paper_version_id=@VersionId;
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT @Total=COUNT(*) FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=N'MAIN';
IF @Total=0 THROW 51050,'Add at least one MAIN question before checking similarity.',1;
-- Corpus: latest Director-approved version of each same-course paper in earlier sessions.
DECLARE @Sources TABLE(version_id int PRIMARY KEY);
INSERT @Sources
SELECT MAX(r.reviewed_version_id) FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id
WHERE r.review_stage=N'DIRECTOR' AND r.decision=N'APPROVED' AND o.course_id=@Course AND (s.starts_on<@SessionStart OR (s.starts_on=@SessionStart AND EXISTS(SELECT 1 FROM dbo.vw_CourseExam cur JOIN dbo.EXAM_CYCLE src ON src.exam_cycle_id=ce.exam_cycle_id WHERE cur.course_exam_id=@Exam AND cur.session_id=s.session_id AND cur.exam_type=N'Final' AND UPPER(REPLACE(src.exam_type,' ','')) IN('MID','MIDS','MIDTERM')))) AND p.deleted_at IS NULL GROUP BY p.paper_id;
DECLARE @Corpus nvarchar(max)=(SELECT CONVERT(varchar(18),row_version,1) AS workspace_token,JSON_QUERY((SELECT version_id FROM @Sources ORDER BY version_id FOR JSON PATH)) AS sources FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
INSERT dbo.SIMILARITY_RUN(paper_version_id,match_mode,algorithm_version,corpus_scope,corpus_hash,aggregation_method,run_status)
VALUES(@VersionId,N'EXACT',N'ExactText-v1: trim outer spaces; case-sensitive; stem and ordered part text/tree; ignore marks/CLOs',@Corpus,CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Corpus),2),N'Distinct current MAIN questions per source / total current MAIN questions',N'PENDING');
SET @RunId=CONVERT(int,SCOPE_IDENTITY());
DECLARE @Signatures TABLE(item_id int PRIMARY KEY,version_id int NOT NULL,sig varbinary(32) NOT NULL);
INSERT @Signatures
SELECT i.paper_item_id,i.paper_version_id,HASHBYTES('SHA2_256',
 (SELECT LTRIM(RTRIM(qv.prompt_text)) AS stem,
 (SELECT qp.part_kind,qp.part_label,LTRIM(RTRIM(qp.part_text)) AS body,parent.part_label AS parent_label,
 ROW_NUMBER() OVER(ORDER BY qp.part_order) AS position
 FROM dbo.QUESTION_PART qp LEFT JOIN dbo.QUESTION_PART parent ON parent.question_part_id=qp.parent_part_id
 WHERE qp.question_version_id=i.question_version_id ORDER BY qp.part_order FOR JSON PATH) AS parts,
 (SELECT f.checksum,a.display_order,qp.part_label FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id LEFT JOIN dbo.QUESTION_PART qp ON qp.question_part_id=a.question_part_id WHERE a.question_version_id=i.question_version_id ORDER BY a.display_order,a.attachment_id FOR JSON PATH) AS attachments
 FOR JSON PATH,WITHOUT_ARRAY_WRAPPER))
FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id
WHERE i.placement=N'MAIN' AND (i.paper_version_id=@VersionId OR EXISTS(SELECT 1 FROM @Sources s WHERE s.version_id=i.paper_version_id));
INSERT dbo.QUESTION_MATCH(similarity_run_id,current_item_id,source_item_id,similarity_percent)
SELECT @RunId,c.item_id,s.item_id,100 FROM @Signatures c JOIN @Signatures s ON s.sig=c.sig AND s.version_id<>@VersionId WHERE c.version_id=@VersionId;
INSERT dbo.PAPER_MATCH(similarity_run_id,source_paper_version_id,similarity_percent)
SELECT @RunId,src.version_id,CONVERT(decimal(10,2),100.0*COUNT(DISTINCT qm.current_item_id)/@Total)
FROM @Sources src LEFT JOIN @Signatures sig ON sig.version_id=src.version_id LEFT JOIN dbo.QUESTION_MATCH qm ON qm.source_item_id=sig.item_id AND qm.similarity_run_id=@RunId GROUP BY src.version_id;
UPDATE dbo.SIMILARITY_RUN SET run_status=N'COMPLETED',computed_at=SYSUTCDATETIME(),overall_percent=(SELECT CONVERT(decimal(10,2),100.0*COUNT(DISTINCT current_item_id)/@Total) FROM dbo.QUESTION_MATCH WHERE similarity_run_id=@RunId) WHERE similarity_run_id=@RunId;
SELECT @RunId AS similarity_run_id,@Total AS total_main_questions;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',159); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_StartSemanticSimilarity
@ActorId int,@VersionId int,@AlgorithmVersion nvarchar(200)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Exam int,@Course int,@Start date,@Corpus nvarchar(max),@RunId int;
SELECT @Exam=p.course_exam_id,@Course=o.course_id,@Start=s.starts_on FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id WHERE v.paper_version_id=@VersionId;
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=N'MAIN') THROW 51050,'MAIN questions required.',1;
DECLARE @Sources TABLE(version_id int PRIMARY KEY);
INSERT @Sources SELECT MAX(r.reviewed_version_id) FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.COURSE_EXAM ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.COURSE_OFFERING o ON o.offering_id=ce.offering_id JOIN dbo.ACADEMIC_SESSION s ON s.session_id=o.session_id WHERE r.review_stage=N'DIRECTOR' AND r.decision=N'APPROVED' AND o.course_id=@Course AND (s.starts_on<@Start OR (s.starts_on=@Start AND EXISTS(SELECT 1 FROM dbo.vw_CourseExam cur JOIN dbo.EXAM_CYCLE src ON src.exam_cycle_id=ce.exam_cycle_id WHERE cur.course_exam_id=@Exam AND cur.session_id=s.session_id AND cur.exam_type=N'Final' AND UPPER(REPLACE(src.exam_type,' ','')) IN('MID','MIDS','MIDTERM')))) AND p.deleted_at IS NULL GROUP BY p.paper_id;
SELECT @Corpus=(SELECT CONVERT(varchar(18),row_version,1) AS workspace_token,JSON_QUERY((SELECT version_id FROM @Sources ORDER BY version_id FOR JSON PATH)) AS sources FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
INSERT dbo.SIMILARITY_RUN(paper_version_id,match_mode,algorithm_version,corpus_scope,corpus_hash,aggregation_method,run_status)
VALUES(@VersionId,N'SEMANTIC',@AlgorithmVersion,@Corpus,CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Corpus),2),N'Average best source-question score per current MAIN question; absent pairs=0',N'PENDING');
SET @RunId=CONVERT(int,SCOPE_IDENTITY());
SELECT @RunId AS similarity_run_id,@Corpus AS corpus_scope;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',160); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_AddOutlineCLO
@ActorId int,@OutlineId int,@Code nvarchar(40),@Statement nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE o.outline_id=@OutlineId;
IF @Dept IS NULL THROW 51010,'Outline missing or published.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_OFFERING o JOIN dbo.OFFERING_SECTION os ON os.offering_id=o.offering_id
 JOIN dbo.TEACHING_ASSIGNMENT ta ON ta.offering_section_id=os.offering_section_id
 WHERE o.outline_id=@OutlineId AND ta.teacher_user_id=@ActorId AND ta.starts_at<=SYSUTCDATETIME()
 AND (ta.ends_at IS NULL OR ta.ends_at>SYSUTCDATETIME())) THROW 51001,'This outline requires an assigned course teacher.',1;
INSERT dbo.CLO(outline_id,clo_code,clo_statement) OUTPUT inserted.clo_id VALUES(@OutlineId,@Code,@Statement);
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',161); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_UpdateOutlineCLO
@ActorId int,@CloId int,@Code nvarchar(40),@Statement nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int,@OutlineId int;
SELECT @OutlineId=o.outline_id,@Dept=c.owner_department_id FROM dbo.CLO clo JOIN dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) ON o.outline_id=clo.outline_id JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE clo.clo_id=@CloId;
IF @Dept IS NULL THROW 51010,'CLO missing or outline already published.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.COURSE_OFFERING o JOIN dbo.OFFERING_SECTION os ON os.offering_id=o.offering_id
 JOIN dbo.TEACHING_ASSIGNMENT ta ON ta.offering_section_id=os.offering_section_id
 WHERE o.outline_id=@OutlineId AND ta.teacher_user_id=@ActorId AND ta.starts_at<=SYSUTCDATETIME()
 AND (ta.ends_at IS NULL OR ta.ends_at>SYSUTCDATETIME())) THROW 51001,'This outline requires an assigned course teacher.',1;
IF EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE clo_id=@CloId) THROW 51010,'Approved CLO wording is frozen. Define a new outcome.',1;
UPDATE dbo.CLO SET clo_code=@Code,clo_statement=@Statement WHERE clo_id=@CloId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',162); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_ProposeExamCLOs TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',163); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetSetterChoices TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',164); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_RemindPaperSetter TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',165); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_SendDueReminders TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',166); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_PublishOutline
@ActorId int,@OutlineId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @Dept int;
SELECT @Dept=c.owner_department_id FROM dbo.COURSE_OUTLINE o WITH(UPDLOCK,HOLDLOCK) JOIN dbo.COURSE c ON c.course_id=o.course_id WHERE o.outline_id=@OutlineId AND o.published_at IS NULL;
IF @Dept IS NULL THROW 51010,'Draft outline not found.',1;
EXEC dbo.usp_RequireRole @ActorId,N'HOD',@Dept;
IF NOT EXISTS(SELECT 1 FROM dbo.TOPIC WHERE outline_id=@OutlineId) THROW 51010,'Add outline topics first.',1;
UPDATE dbo.COURSE_OUTLINE SET published_at=SYSUTCDATETIME() WHERE outline_id=@OutlineId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',167); SET NOEXEC ON; END;
GO
CREATE OR ALTER FUNCTION dbo.fn_CanAccessExam(@ActorId int,@ExamId int)
RETURNS bit AS
BEGIN
 DECLARE @Allowed bit=0;
 SELECT @Allowed=1 FROM dbo.vw_CourseExam ce WHERE ce.course_exam_id=@ExamId
 AND (EXISTS(SELECT 1 FROM dbo.vw_ActiveUserRole r WHERE r.user_id=@ActorId AND
 (r.role_code IN(N'DIRECTOR',N'DATA_CELL') OR (r.role_code=N'HOD' AND (r.department_id IS NULL OR r.department_id=ce.lead_department_id))))
 OR EXISTS(SELECT 1 FROM dbo.TEACHING_ASSIGNMENT ta JOIN dbo.OFFERING_SECTION os ON os.offering_section_id=ta.offering_section_id JOIN dbo.vw_ActiveUserRole r ON r.user_id=ta.teacher_user_id AND r.role_code=N'TEACHER'
 WHERE os.offering_id=ce.offering_id AND ta.teacher_user_id=@ActorId AND ta.starts_at<=SYSUTCDATETIME() AND (ta.ends_at IS NULL OR ta.ends_at>SYSUTCDATETIME()))
 OR EXISTS(SELECT 1 FROM dbo.DIRECTOR_DELEGATION dd JOIN dbo.vw_ActiveUserRole gr ON gr.user_role_id=dd.grantor_user_role_id AND gr.role_code=N'DIRECTOR'
 JOIN dbo.APP_USER u ON u.user_id=dd.delegate_user_id AND u.is_active=1
 WHERE dd.delegate_user_id=@ActorId AND dd.revoked_at IS NULL AND dd.starts_at<=SYSUTCDATETIME() AND dd.ends_at>SYSUTCDATETIME()));
 RETURN @Allowed;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',168); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SubmitPaper
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
DECLARE @PaperId int,@Exam int,@SubmissionId int;
SELECT @PaperId=p.paper_id,@Exam=p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER WHERE paper_id=@PaperId AND workflow_status=N'DRAFT') THROW 51040,'Only a draft may be submitted.',1;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND ended_at IS NULL AND due_at>=SYSUTCDATETIME())
 THROW 51040,'Submission deadline has passed or is pending. Contact the Director.',1;
EXEC dbo.usp_FreezeReviewVersion @VersionId,@Exam,1;
INSERT dbo.PAPER_SUBMISSION(paper_version_id,submission_number,submitted_by_user_id,submitted_at)
SELECT @VersionId,revision_number,@ActorId,SYSUTCDATETIME() FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
SET @SubmissionId=CONVERT(int,SCOPE_IDENTITY());

UPDATE dbo.PAPER SET workflow_status=N'SUBMITTED' WHERE paper_id=@PaperId;
INSERT dbo.AUDIT_EVENT(actor_user_id,entity_type,entity_key,action,occurred_at) VALUES(@ActorId,N'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),N'SUBMITTED',SYSUTCDATETIME());
SELECT @SubmissionId AS submission_id;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',169); SET NOEXEC ON; END;
GO
COMMIT;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'011_ExamWorkflow.sql',170); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 012_LocalChecker.sql
   ===================================================================== */
IF DB_NAME()<>N'BIIT_FYP_PaperSetting' OR OBJECT_ID('dbo.DEADLINE_REMINDER','U') IS NULL THROW 51400,'Install 011 on this database first.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'012_LocalChecker.sql',171); SET NOEXEC ON; END;
GO
-- One worker owns the queue for the lifetime of its database connection.
-- A process crash releases the session lock and leaves the pending run available for retry.
CREATE OR ALTER PROCEDURE dbo.usp_ReadSemanticJob AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Lock int,@Run int,@Version int,@Scope nvarchar(max);
 EXEC @Lock=sys.sp_getapplock @Resource='BIIT semantic worker',@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=0;
 IF @Lock<0 RETURN;
 SELECT TOP(1) @Run=similarity_run_id,@Version=paper_version_id,@Scope=corpus_scope FROM dbo.SIMILARITY_RUN
 WHERE run_status='PENDING' AND match_mode='SEMANTIC' AND algorithm_version='local-minilm-v1' ORDER BY similarity_run_id;
 IF @Run IS NULL RETURN;
 SELECT @Run AS run_id,@Version AS current_version_id;
 SELECT i.paper_version_id,i.paper_item_id,CONCAT(q.prompt_text,N' ',parts.part_text) AS question_text
 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION q ON q.question_version_id=i.question_version_id
 OUTER APPLY(SELECT STRING_AGG(CONVERT(nvarchar(max),p.part_text),N' ') WITHIN GROUP(ORDER BY p.part_order,p.question_part_id) AS part_text
 FROM dbo.QUESTION_PART p WHERE p.question_version_id=i.question_version_id) parts
 WHERE i.placement='MAIN' AND (i.paper_version_id=@Version OR EXISTS(
 SELECT 1 FROM OPENJSON(@Scope,'$.sources') WITH(version_id int) s WHERE s.version_id=i.paper_version_id))
 ORDER BY i.paper_version_id,i.sort_order;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'012_LocalChecker.sql',172); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_ReadSemanticJob TO biit_checker_executor;
GRANT EXECUTE ON dbo.usp_StartSemanticSimilarity TO biit_api_executor;
COMMIT;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'012_LocalChecker.sql',173); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 013_ArchiveAndTrash.sql
   ===================================================================== */
IF DB_NAME()<>N'BIIT_FYP_PaperSetting' OR OBJECT_ID('dbo.usp_ReadSemanticJob','P') IS NULL THROW 51400,'Install 012 first.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',174); SET NOEXEC ON; END;
GO
IF NOT EXISTS(SELECT 1 FROM sys.check_constraints WHERE name='CK_PaperItem_WithTrash')
BEGIN
 ALTER TABLE dbo.PAPER_ITEM DROP CONSTRAINT CK_PAPER_ITEM_1;
 ALTER TABLE dbo.PAPER_ITEM ADD CONSTRAINT CK_PaperItem_WithTrash CHECK(placement IN('MAIN','EXTRA','TRASH'));
END;
IF OBJECT_ID('dbo.DRAFT_ITEM_TRASH','U') IS NULL
CREATE TABLE dbo.DRAFT_ITEM_TRASH(
 paper_item_id int PRIMARY KEY REFERENCES dbo.PAPER_ITEM(paper_item_id),
 original_placement nvarchar(40) NOT NULL CHECK(original_placement IN('MAIN','EXTRA')),
 removed_by_user_id int NOT NULL REFERENCES dbo.APP_USER(user_id),
 removed_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',175); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SetQuestionTrash @ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@ItemId int,@Restore bit
AS
BEGIN
 SET NOCOUNT ON;
 -- Checked before XACT_ABORT so a caller-owned transaction is never rolled back here.
 IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
 SET XACT_ABORT ON;
 BEGIN TRY
 BEGIN TRANSACTION;
 EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
 DECLARE @Old nvarchar(40),@New nvarchar(40);
 SELECT @Old=placement FROM dbo.PAPER_ITEM WHERE paper_item_id=@ItemId AND paper_version_id=@VersionId;
 IF @Old IS NULL OR @Restore IS NULL THROW 51031,'Select a question from this draft.',1;
 IF @Restore=1
 BEGIN
    SELECT @New=original_placement FROM dbo.DRAFT_ITEM_TRASH WHERE paper_item_id=@ItemId;
    IF @Old<>'TRASH' OR @New IS NULL THROW 51031,'Select a question from Trash.',1;
    DELETE dbo.DRAFT_ITEM_TRASH WHERE paper_item_id=@ItemId;
 END
 ELSE
 BEGIN
    IF @Old='TRASH' THROW 51031,'Question is already in Trash.',1;
    INSERT dbo.DRAFT_ITEM_TRASH(paper_item_id,original_placement,removed_by_user_id) VALUES(@ItemId,@Old,@ActorId);
    SET @New='TRASH';
 END;
 UPDATE dbo.PAPER_ITEM SET placement=@New,sort_order=(SELECT ISNULL(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@New)
 WHERE paper_item_id=@ItemId;
 UPDATE dbo.PAPER_VERSION SET content_hash='DRAFT' WHERE paper_version_id=@VersionId;
 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
 SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',176); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetDraftTrash @ActorId int,@VersionId int AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
 EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
 SELECT i.paper_item_id,q.prompt_text,t.original_placement,t.removed_at
 FROM dbo.PAPER_ITEM i JOIN dbo.DRAFT_ITEM_TRASH t ON t.paper_item_id=i.paper_item_id JOIN dbo.QUESTION_VERSION q ON q.question_version_id=i.question_version_id
 WHERE i.paper_version_id=@VersionId ORDER BY t.removed_at DESC;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',177); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetPaperWorkspace
@ActorId int,@VersionId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
SELECT ce.*,v.paper_version_id,v.revision_number,v.instructions,v.frozen_at,v.row_version,ps.added_marks,ps.main_question_count FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.vw_CourseExam ce ON ce.course_exam_id=p.course_exam_id JOIN dbo.vw_PaperVersionSummary ps ON ps.paper_version_id=v.paper_version_id WHERE v.paper_version_id=@VersionId;
SELECT i.*,qv.prompt_text,qv.difficulty,q.author_user_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH' ORDER BY i.placement,i.sort_order;
SELECT qp.* FROM dbo.QUESTION_PART qp JOIN dbo.PAPER_ITEM i ON i.question_version_id=qp.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement<>N'TRASH' ORDER BY i.sort_order,qp.part_order;
SELECT m.*,c.clo_code,c.clo_statement,ck.check_status,ck.explanation FROM dbo.CLO_MAPPING m JOIN dbo.PAPER_ITEM i ON i.question_version_id=m.question_version_id JOIN dbo.EXAM_CLO ec ON ec.exam_clo_id=m.exam_clo_id JOIN dbo.CLO c ON c.clo_id=ec.clo_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId AND i.placement<>'TRASH';
SELECT * FROM dbo.COMMENT WHERE paper_version_id=@VersionId ORDER BY comment_id;
SELECT * FROM dbo.vw_RequiredCoverage WHERE course_exam_id=@Exam;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',178); SET NOEXEC ON; END;
GO
CREATE OR ALTER VIEW dbo.vw_ApprovedArchive AS
SELECT v.paper_version_id,v.revision_number,e.course_id,e.course_code,e.session_id,e.session_name,e.exam_type,a.starts_on
FROM dbo.REVIEW r JOIN dbo.PAPER_VERSION v ON v.paper_version_id=r.reviewed_version_id
JOIN dbo.PAPER p ON p.paper_id=v.paper_id JOIN dbo.vw_CourseExam e ON e.course_exam_id=p.course_exam_id
JOIN dbo.ACADEMIC_SESSION a ON a.session_id=e.session_id
WHERE r.review_stage='DIRECTOR' AND r.decision='APPROVED' AND p.deleted_at IS NULL;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',179); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_GetArchiveSources @ActorId int,@VersionId int AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
 EXEC dbo.usp_RequireExamAccess @ActorId,@Exam;
 SELECT s.paper_version_id,s.course_code,s.session_name,s.exam_type,s.revision_number FROM dbo.vw_ApprovedArchive s
 JOIN dbo.vw_CourseExam e ON e.course_exam_id=@Exam AND e.course_id=s.course_id
 JOIN dbo.ACADEMIC_SESSION currentTerm ON currentTerm.session_id=e.session_id
 WHERE s.starts_on<currentTerm.starts_on OR (s.session_id=e.session_id AND e.exam_type='Final' AND UPPER(REPLACE(s.exam_type,' ','')) IN('MID','MIDS','MIDTERM'));
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',180); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SaveQuestion
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Prompt nvarchar(max),@Difficulty nvarchar(40),
@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max),@PaperItemId int=NULL,@Placement nvarchar(40)=N'EXTRA',@ReviewSubmissionId int=NULL,@EditReason nvarchar(500)=NULL,@DelegationId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@ExamId int,@Actual binary(8),@Frozen datetime2(0),@QId int,@OldQV int,@NewQV int,@Revision int,@IsSetter bit=0;
DECLARE @SourceVersion int=@VersionId,@SourceQuestion int,@RoleId int;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
    SELECT @PaperId=p.paper_id,@ExamId=p.course_exam_id FROM dbo.PAPER_REVIEW_VERSION link
    JOIN dbo.PAPER_VERSION v ON v.paper_version_id=link.paper_version_id
    JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id
    WHERE link.submission_id=@ReviewSubmissionId AND link.paper_version_id=@SourceVersion
      AND v.frozen_at IS NOT NULL AND v.row_version=@ExpectedRowVersion
      AND p.workflow_status IN ('SUBMITTED','HOD_REVIEWED');
    IF @PaperId IS NULL OR EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@SourceVersion)
        THROW 51040,'Review revision is stale or closed.',1;
    IF NULLIF(TRIM(@EditReason),'') IS NULL THROW 51031,'Explain the revision.',1;
    SELECT @SourceQuestion=question_version_id FROM dbo.PAPER_ITEM
    WHERE paper_version_id=@SourceVersion AND paper_item_id=@PaperItemId AND placement<>'TRASH';
    IF @SourceQuestion IS NULL THROW 51031,'Select an item from the reviewed version.',1;
    INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,
        revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
    SELECT paper_id,revision_number+1,@SourceVersion,@ActorId,SYSUTCDATETIME(),@EditReason,instructions,
        'DRAFT',required_marks_snapshot,duration_minutes_snapshot FROM dbo.PAPER_VERSION WHERE paper_version_id=@SourceVersion;
    SET @VersionId=CONVERT(int,SCOPE_IDENTITY());
    INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
    SELECT @VersionId,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@SourceVersion AND placement<>'TRASH';
    SELECT @PaperItemId=paper_item_id FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@SourceQuestion;
    SET @IsSetter=1; -- Is branch mein sirf tasdeeq shuda Director copied item edit karta hai.
END
ELSE
BEGIN
SELECT @PaperId=v.paper_id,@ExamId=p.course_exam_id,@Actual=v.row_version,@Frozen=v.frozen_at FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF @PaperId IS NULL OR @Frozen IS NOT NULL OR @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51031,'Draft missing, frozen or stale. Reload.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND revision_number>(SELECT revision_number FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId)) THROW 51031,'Only latest draft is editable.',1;
EXEC dbo.usp_RequireCurrentExam @ExamId;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT WHERE paper_id=@PaperId AND teacher_user_id=@ActorId AND left_at IS NULL) THROW 51031,'Not a paper contributor.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) SET @IsSetter=1;
IF @IsSetter=0 AND @Placement<>N'EXTRA' THROW 51031,'Contributors add extra questions; setter selects MAIN questions.',1;
END;
IF @Placement IS NULL OR @Placement NOT IN('MAIN','EXTRA') THROW 51031,'Choose MAIN or EXTRA.',1;
IF @PaperItemId IS NOT NULL BEGIN
 SELECT @QId=qv.question_id,@OldQV=qv.question_version_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id
 WHERE i.paper_item_id=@PaperItemId AND i.paper_version_id=@VersionId AND i.placement<>'TRASH' AND (@IsSetter=1 OR (q.author_user_id=@ActorId AND i.placement=N'EXTRA'));
 IF @QId IS NULL THROW 51031,'Question not found or cannot be edited by you.',1;
END;
IF NULLIF(LTRIM(RTRIM(@Prompt)),N'') IS NULL OR ISJSON(@PartsJson)<>1 OR ISJSON(@CloMappingsJson)<>1 THROW 51031,'Prompt, parts JSON and mappings JSON are required.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 SELECT @VersionId,@NewQV,@Placement,COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement;
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_FreezeReviewVersion @VersionId,@ExamId,0;
    INSERT dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id) VALUES(@ReviewSubmissionId,@VersionId);
    INSERT dbo.AUDIT_EVENT(actor_user_id,delegation_id,entity_type,entity_key,action,before_data,after_data,occurred_at)
    VALUES(@ActorId,@DelegationId,'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),'DIRECTOR_EDIT',
        (SELECT @SourceVersion AS paper_version_id,@OldQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
        (SELECT @VersionId AS paper_version_id,@NewQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());
END;
SELECT @VersionId AS paper_version_id,@PaperItemId AS paper_item_id,@NewQV AS question_version_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',181); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_InsertArchiveQuestion
 @ActorId int,@PaperId int,@ExamId int,@VersionId int,@SourceItem int,@OldQV int,
 @Prompt nvarchar(max),@Difficulty nvarchar(40),@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Placement nvarchar(40)='MAIN',@PaperItemId int,@QId int,@NewQV int,@Revision int;
 IF NULLIF(TRIM(@Prompt),'') IS NULL OR ISNULL(ISJSON(@PartsJson,ARRAY),0)<>1 OR ISNULL(ISJSON(@CloMappingsJson,ARRAY),0)<>1
 THROW 51031,'Check the pasted text, marks, topics and outcomes.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 SELECT @VersionId,@NewQV,@Placement,COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement;
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;

 UPDATE dbo.QUESTION SET source_paper_item_id=@SourceItem WHERE question_id=@QId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',182); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_PasteArchiveQuestions @ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@SourceVersionId int,@Questions nvarchar(max),@IncludeInstructions bit=0
AS
BEGIN
 SET NOCOUNT ON;
 IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
 SET XACT_ABORT ON;
 BEGIN TRY
 BEGIN TRANSACTION;
 EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
 DECLARE @Sources TABLE(version_id int PRIMARY KEY,code nvarchar(100),session_name nvarchar(200),exam_type nvarchar(40),revision int);
 INSERT @Sources EXEC dbo.usp_GetArchiveSources @ActorId,@VersionId;
 IF NOT EXISTS(SELECT 1 FROM @Sources WHERE version_id=@SourceVersionId) THROW 51031,'Choose an approved past paper of this subject.',1;
 IF ISNULL(ISJSON(@Questions,ARRAY),0)<>1 THROW 51031,'Supply the edited questions as an array.',1;
 IF EXISTS (SELECT 1 FROM OPENJSON(@Questions) WHERE type<>5) THROW 51031,'Supply a question object for each selection.',1;
 IF NOT EXISTS(SELECT 1 FROM OPENJSON(@Questions)) THROW 51031,'Select questions for Paste.',1;
 DECLARE @Exam int,@Paper int,@Item int,@OldQV int,@Prompt nvarchar(max),@Difficulty nvarchar(40),@Parts nvarchar(max),@Maps nvarchar(max);
 SELECT @Exam=p.course_exam_id,@Paper=p.paper_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
 DECLARE items CURSOR LOCAL FAST_FORWARD FOR
 SELECT x.sourceItemId,x.prompt,x.difficulty,x.parts,x.mappings FROM OPENJSON(@Questions) j
 CROSS APPLY OPENJSON(j.value) WITH(sourceItemId int,prompt nvarchar(max),difficulty nvarchar(40),parts nvarchar(max) AS JSON,mappings nvarchar(max) AS JSON) x ORDER BY CONVERT(int,j.[key]);
 OPEN items;
 FETCH NEXT FROM items INTO @Item,@Prompt,@Difficulty,@Parts,@Maps;
 WHILE @@FETCH_STATUS=0
 BEGIN
    SET @OldQV=(SELECT question_version_id FROM dbo.PAPER_ITEM WHERE paper_version_id=@SourceVersionId AND paper_item_id=@Item AND placement='MAIN');
    IF @OldQV IS NULL THROW 51031,'Source question missing.',1;
    EXEC dbo.usp_InsertArchiveQuestion @ActorId,@Paper,@Exam,@VersionId,@Item,@OldQV,@Prompt,@Difficulty,@Parts,@Maps;
    FETCH NEXT FROM items INTO @Item,@Prompt,@Difficulty,@Parts,@Maps;
 END;
 CLOSE items; DEALLOCATE items;
 IF @IncludeInstructions=1
    UPDATE dest SET instructions=src.instructions FROM dbo.PAPER_VERSION dest JOIN dbo.PAPER_VERSION src ON src.paper_version_id=@SourceVersionId WHERE dest.paper_version_id=@VersionId;
 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
 SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',183); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_SetQuestionTrash TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',184); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetDraftTrash TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',185); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_GetArchiveSources TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',186); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_PasteArchiveQuestions TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',187); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_FailSimilarityRun TO biit_checker_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',188); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_PreviewArchivePaper @ActorId int,@VersionId int,@SourceVersionId int AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Exam int=(SELECT p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId);
 DECLARE @Sources TABLE(version_id int,code nvarchar(100),session_name nvarchar(200),exam_type nvarchar(40),revision int);
 INSERT @Sources EXEC dbo.usp_GetArchiveSources @ActorId,@VersionId;
 IF NOT EXISTS(SELECT 1 FROM @Sources WHERE version_id=@SourceVersionId) THROW 51031,'Select an approved past paper of this subject.',1;
 SELECT instructions,required_marks_snapshot,duration_minutes_snapshot FROM dbo.PAPER_VERSION WHERE paper_version_id=@SourceVersionId;
 SELECT i.paper_item_id,i.sort_order,q.question_version_id,q.prompt_text,q.difficulty FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION q ON q.question_version_id=i.question_version_id WHERE i.paper_version_id=@SourceVersionId AND i.placement='MAIN' ORDER BY i.sort_order;
 SELECT i.paper_item_id,p.*,par.part_order AS parent_key FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART p ON p.question_version_id=i.question_version_id LEFT JOIN dbo.QUESTION_PART par ON par.question_part_id=p.parent_part_id WHERE i.paper_version_id=@SourceVersionId AND i.placement='MAIN' ORDER BY i.sort_order,p.part_order;
 SELECT i.paper_item_id,m.question_part_id,c.clo_id,c.clo_code,c.clo_statement FROM dbo.PAPER_ITEM i JOIN dbo.CLO_MAPPING m ON m.question_version_id=i.question_version_id JOIN dbo.EXAM_CLO ec ON ec.exam_clo_id=m.exam_clo_id JOIN dbo.CLO c ON c.clo_id=ec.clo_id WHERE i.paper_version_id=@SourceVersionId AND i.placement='MAIN';
 SELECT i.paper_item_id,a.attachment_id,a.question_part_id,a.display_order,f.original_name FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_ATTACHMENT a ON a.question_version_id=i.question_version_id JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id WHERE i.paper_version_id=@SourceVersionId AND i.placement='MAIN' ORDER BY i.sort_order,a.display_order;
 SELECT ct.topic_id,t.topic_title FROM dbo.EXAM_COMMON_TOPIC ct JOIN dbo.TOPIC t ON t.topic_id=ct.topic_id WHERE ct.course_exam_id=@Exam;
 SELECT ec.exam_clo_id,c.clo_id,c.clo_code,c.clo_statement FROM dbo.EXAM_CLO ec JOIN dbo.CLO c ON c.clo_id=ec.clo_id WHERE ec.course_exam_id=@Exam;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',189); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_PreviewArchivePaper TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',190); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_MovePaperItem
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@PaperItemId int,@Placement nvarchar(40)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
IF @Placement NOT IN(N'MAIN',N'EXTRA') THROW 51031,'Placement must be MAIN or EXTRA.',1;
UPDATE dbo.PAPER_ITEM SET placement=@Placement,sort_order=(SELECT COALESCE(MAX(sort_order),0)+1 FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement) WHERE paper_item_id=@PaperItemId AND paper_version_id=@VersionId AND placement<>'TRASH';
IF @@ROWCOUNT=0 THROW 51031,'Paper item not found.',1;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',191); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_StartPaperRevision
@ActorId int,@PaperId int,@Reason nvarchar(500)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @ExamId int,@Status nvarchar(40),@Previous int,@Revision int,@New int;
SELECT @ExamId=course_exam_id,@Status=workflow_status FROM dbo.PAPER WITH(UPDLOCK,HOLDLOCK) WHERE paper_id=@PaperId AND deleted_at IS NULL;
IF @ExamId IS NULL OR @Status NOT IN(N'ASSIGNED',N'DRAFT',N'CHANGES_REQUESTED') THROW 51030,'Paper cannot start a revision in this state.',1;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) THROW 51030,'Only the setter can start a revision.',1;
EXEC dbo.usp_RequireCurrentExam @ExamId;
IF EXISTS(SELECT 1 FROM dbo.COURSE_EXAM WITH(UPDLOCK,HOLDLOCK) WHERE course_exam_id=@ExamId AND scope_locked_at IS NULL)
BEGIN
 IF NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE course_exam_id=@ExamId) THROW 51030,'HOD must approve term CLOs first.',1;
 INSERT dbo.EXAM_COMMON_TOPIC(course_exam_id,topic_id) SELECT @ExamId,topic_id FROM dbo.vw_ComputedCommonTopic WHERE course_exam_id=@ExamId;
 IF @@ROWCOUNT=0 THROW 51030,'All sections must submit coverage and share at least one topic.',1;
 UPDATE dbo.COURSE_EXAM SET scope_locked_at=SYSUTCDATETIME() WHERE course_exam_id=@ExamId;
END;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND frozen_at IS NULL) THROW 51030,'An editable draft already exists; open it.',1;
SELECT TOP(1) @Previous=paper_version_id,@Revision=revision_number FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId ORDER BY revision_number DESC;
INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
SELECT @PaperId,COALESCE(@Revision,0)+1,@Previous,@ActorId,SYSUTCDATETIME(),@Reason,
 (SELECT instructions FROM dbo.PAPER_VERSION WHERE paper_version_id=@Previous),N'DRAFT',required_marks,duration_minutes FROM dbo.COURSE_EXAM WHERE course_exam_id=@ExamId;
SET @New=CONVERT(int,SCOPE_IDENTITY());
INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
SELECT @New,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@Previous AND placement<>'TRASH';
UPDATE dbo.PAPER SET workflow_status=N'DRAFT' WHERE paper_id=@PaperId;
SELECT * FROM dbo.vw_PaperVersionSummary WHERE paper_version_id=@New;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',192); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_FreezeReviewVersion
    @VersionId int,@Exam int,@RequireAlignment bit
AS
BEGIN
SET NOCOUNT ON;
DECLARE @Content nvarchar(max);
IF NOT EXISTS(SELECT 1 FROM dbo.vw_PaperVersionSummary WHERE paper_version_id=@VersionId AND main_question_count>0 AND added_marks=required_marks_snapshot) THROW 51040,'MAIN question marks must equal required marks.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND NOT EXISTS(SELECT 1 FROM dbo.QUESTION_PART qp WHERE qp.question_version_id=i.question_version_id AND qp.part_kind=N'ITEM')) THROW 51040,'A MAIN question has no mark-bearing parts.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@Exam AND topic_id=qp.topic_id)) THROW 51040,'Question topic is outside the locked common topics.',1;
-- Each ITEM needs a mapping on itself or on its entire question. Group-only mapping does not cover children.
IF EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM'
 AND NOT EXISTS(SELECT 1 FROM dbo.CLO_MAPPING m WHERE m.question_version_id=i.question_version_id AND (m.question_part_id IS NULL OR m.question_part_id=qp.question_part_id))) THROW 51040,'Every scored part needs a question-level or part-level CLO mapping.',1;
IF @RequireAlignment=1 AND EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.CLO_MAPPING m ON m.question_version_id=i.question_version_id LEFT JOIN dbo.vw_LatestCLOCheck ck ON ck.mapping_id=m.mapping_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND (ck.check_status IS NULL OR ck.check_status<>N'ALIGNED')) THROW 51040,'All claimed CLO mappings need an ALIGNED check before submission.',1;
INSERT dbo.PAPER_VERSION_COMMON_TOPIC(paper_version_id,topic_id,topic_title_snapshot) SELECT @VersionId,t.topic_id,t.topic_title FROM dbo.EXAM_COMMON_TOPIC ct JOIN dbo.TOPIC t ON t.topic_id=ct.topic_id WHERE ct.course_exam_id=@Exam;
INSERT dbo.PAPER_TOPIC_CHECK(paper_version_id,question_part_id,common_topic_id,check_status,explanation)
SELECT @VersionId,qp.question_part_id,ct.common_topic_id,N'ELIGIBLE',N'Topic belongs to the locked common-topic set.' FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_PART qp ON qp.question_version_id=i.question_version_id JOIN dbo.EXAM_COMMON_TOPIC ct ON ct.course_exam_id=@Exam AND ct.topic_id=qp.topic_id WHERE i.paper_version_id=@VersionId AND i.placement=N'MAIN' AND qp.part_kind=N'ITEM';
SELECT @Content=(SELECT v.instructions,v.required_marks_snapshot,v.duration_minutes_snapshot,
 (SELECT i.placement,i.sort_order,qv.prompt_text,qv.difficulty,
 (SELECT qp.parent_part_id,qp.part_order,qp.part_text,qp.topic_id,qp.marks,qp.difficulty FROM dbo.QUESTION_PART qp WHERE qp.question_version_id=i.question_version_id ORDER BY qp.part_order FOR JSON PATH) AS parts,
 (SELECT m.question_part_id,m.exam_clo_id FROM dbo.CLO_MAPPING m WHERE m.question_version_id=i.question_version_id ORDER BY m.mapping_id FOR JSON PATH) AS mappings,
 (SELECT a.question_part_id,a.display_order,f.checksum FROM dbo.QUESTION_ATTACHMENT a JOIN dbo.FILE_ASSET f ON f.file_asset_id=a.file_asset_id WHERE a.question_version_id=i.question_version_id ORDER BY a.display_order,a.attachment_id FOR JSON PATH) AS attachments
 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id WHERE i.paper_version_id=@VersionId AND i.placement<>'TRASH' ORDER BY i.placement,i.sort_order FOR JSON PATH) AS questions
 FROM dbo.PAPER_VERSION v WHERE v.paper_version_id=@VersionId FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
UPDATE dbo.PAPER_VERSION SET frozen_at=SYSUTCDATETIME(),content_hash=CONVERT(nvarchar(64),HASHBYTES('SHA2_256',@Content),2) WHERE paper_version_id=@VersionId;

END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',193); SET NOEXEC ON; END;
GO
COMMIT;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'013_ArchiveAndTrash.sql',194); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 014_AcademicWorkbook.sql
   ===================================================================== */
IF DB_NAME()<>N'BIIT_FYP_PaperSetting' OR OBJECT_ID('dbo.usp_PasteArchiveQuestions','P') IS NULL THROW 51400,'Install 013 first.',1;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'014_AcademicWorkbook.sql',195); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_PublishAcademicWorkbook @ActorId int,@FileId int,@Workbook nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 -- Checked before XACT_ABORT so a caller-owned transaction is never rolled back here.
 IF @@TRANCOUNT<>0 THROW 51000,'Use an independent connection.',1;
 SET XACT_ABORT ON;
 IF ISNULL(ISJSON(@Workbook,OBJECT),0)<>1 THROW 51010,'Invalid workbook payload.',1;
 DECLARE @Batch int,@Count int=0,@Lock int,@FileOk bit=0,@Msg nvarchar(2048);
 -- Table variables survive ROLLBACK, so validation problems can be reported after undoing the import.
 DECLARE @Errors TABLE(error_id int IDENTITY(1,1) PRIMARY KEY,sheet_name nvarchar(200) NOT NULL,row_number int NOT NULL,column_name nvarchar(200) NULL,error_message nvarchar(1000) NOT NULL);
 BEGIN TRY
 BEGIN TRANSACTION;
 EXEC dbo.usp_RequireRole @ActorId,'DATA_CELL';
 -- The row lock serializes every request for the same uploaded file.
 IF NOT EXISTS(SELECT 1 FROM dbo.FILE_ASSET WITH(UPDLOCK,HOLDLOCK) WHERE file_asset_id=@FileId AND uploaded_by_user_id=@ActorId AND mime_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') THROW 51001,'Select your own uploaded workbook.',1;
 SET @FileOk=1;
 -- A retry of an already published file returns the first result in the same shape.
 SELECT TOP(1) @Batch=import_batch_id,@Count=rows_added FROM dbo.IMPORT_BATCH
 WHERE file_asset_id=@FileId AND import_status='COMPLETED' ORDER BY import_batch_id;
 IF @Batch IS NULL
 BEGIN
 EXEC @Lock=sys.sp_getapplock @Resource='BIIT academic publish',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
 IF @Lock<0 THROW 51010,'Another workbook is publishing. Retry.',1;

 -- ---------- Validate staff, accounts and role requests before writing anything ----------
 DECLARE @Staff TABLE(entry int PRIMARY KEY,staff_number nvarchar(400),full_name nvarchar(400),email nvarchar(400),department_code nvarchar(400));
 INSERT @Staff SELECT CONVERT(int,j.[key])+1,s.staff_number,s.full_name,s.email,s.department_code
 FROM OPENJSON(@Workbook,'$.Staff') j CROSS APPLY OPENJSON(j.value) WITH(staff_number nvarchar(400),full_name nvarchar(400),email nvarchar(400),department_code nvarchar(400)) s;
 DECLARE @Accounts TABLE(entry int PRIMARY KEY,staff_number nvarchar(400),email nvarchar(400),password_hash nvarchar(400));
 INSERT @Accounts SELECT CONVERT(int,j.[key])+1,a.staff_number,a.email,a.password_hash
 FROM OPENJSON(@Workbook,'$.Accounts') j CROSS APPLY OPENJSON(j.value) WITH(staff_number nvarchar(400),email nvarchar(400),password_hash nvarchar(400)) a;
 DECLARE @Roles TABLE(entry int PRIMARY KEY,staff_number nvarchar(400),role_code nvarchar(400),department_code nvarchar(400));
 INSERT @Roles SELECT CONVERT(int,j.[key])+1,r.staff_number,r.role_code,r.department_code
 FROM OPENJSON(@Workbook,'$.UserRoles') j CROSS APPLY OPENJSON(j.value) WITH(staff_number nvarchar(400),role_code nvarchar(400),department_code nvarchar(400)) r;
 DECLARE @Departments TABLE(department_code nvarchar(400) PRIMARY KEY);
 INSERT @Departments SELECT department_code FROM dbo.DEPARTMENT
 UNION SELECT d.department_code FROM OPENJSON(@Workbook,'$.Departments') WITH(department_code nvarchar(400)) d WHERE NULLIF(d.department_code,N'') IS NOT NULL;

 INSERT @Errors(sheet_name,row_number,column_name,error_message)
 SELECT N'Staff',entry,NULL,CONCAT(N'Staff entry ',entry,N': staff_number, full_name and email are required.')
 FROM @Staff WHERE NULLIF(staff_number,N'') IS NULL OR NULLIF(full_name,N'') IS NULL OR NULLIF(email,N'') IS NULL
 UNION ALL SELECT N'Staff',entry,NULL,CONCAT(N'Staff entry ',entry,N' (',staff_number,N'): staff_number is limited to 200 characters, full_name to 200 and email to 256.')
 FROM @Staff WHERE LEN(staff_number)>200 OR LEN(full_name)>200 OR LEN(email)>256
 UNION ALL SELECT N'Staff',s.entry,N'staff_number',CONCAT(N'Staff entry ',s.entry,N' (',s.staff_number,N'): this staff number appears more than once in the workbook.')
 FROM @Staff s WHERE NULLIF(s.staff_number,N'') IS NOT NULL AND EXISTS(SELECT 1 FROM @Staff o WHERE o.staff_number=s.staff_number AND o.entry<s.entry)
 UNION ALL SELECT N'Staff',s.entry,N'email',CONCAT(N'Staff entry ',s.entry,N' (',s.staff_number,N'): email ',s.email,N' appears more than once in the workbook.')
 FROM @Staff s WHERE NULLIF(s.email,N'') IS NOT NULL AND EXISTS(SELECT 1 FROM @Staff o WHERE o.email=s.email AND o.entry<s.entry)
 UNION ALL SELECT N'Staff',s.entry,N'staff_number',CONCAT(N'Staff entry ',s.entry,N' (',s.staff_number,N'): this staff number already belongs to an account with a different email.')
 FROM @Staff s WHERE EXISTS(SELECT 1 FROM dbo.APP_USER u WHERE u.staff_number=s.staff_number AND u.email<>s.email)
 UNION ALL SELECT N'Staff',s.entry,N'email',CONCAT(N'Staff entry ',s.entry,N' (',s.staff_number,N'): email ',s.email,N' is already used by another staff number.')
 FROM @Staff s WHERE EXISTS(SELECT 1 FROM dbo.APP_USER u WHERE u.email=s.email AND u.staff_number<>s.staff_number)
 UNION ALL SELECT N'Staff',s.entry,N'department_code',CONCAT(N'Staff entry ',s.entry,N' (',s.staff_number,N'): unknown department code ',s.department_code,N'.')
 FROM @Staff s WHERE NULLIF(s.department_code,N'') IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Departments d WHERE d.department_code=s.department_code)
 UNION ALL SELECT N'Staff',s.entry,NULL,CONCAT(N'Staff entry ',s.entry,N' (',s.staff_number,N'): add one Accounts row with the same staff number, email and an initial password for this new account.')
 FROM @Staff s WHERE NULLIF(s.staff_number,N'') IS NOT NULL AND NULLIF(s.email,N'') IS NOT NULL
   AND NOT EXISTS(SELECT 1 FROM dbo.APP_USER u WHERE u.staff_number=s.staff_number AND u.email=s.email)
   AND (SELECT COUNT(*) FROM @Accounts a WHERE a.staff_number=s.staff_number AND a.email=s.email AND LEN(a.password_hash) BETWEEN 30 AND 256)<>1
 UNION ALL SELECT N'Accounts',a.entry,NULL,CONCAT(N'Accounts entry ',a.entry,N' (',a.staff_number,N'): no Staff row or existing account has this staff number and email.')
 FROM @Accounts a WHERE NOT EXISTS(SELECT 1 FROM @Staff s WHERE s.staff_number=a.staff_number AND s.email=a.email)
   AND NOT EXISTS(SELECT 1 FROM dbo.APP_USER u WHERE u.staff_number=a.staff_number AND u.email=a.email)
 UNION ALL SELECT N'UserRoles',r.entry,N'staff_number',CONCAT(N'UserRoles entry ',r.entry,N': unknown staff number ',r.staff_number,N'.')
 FROM @Roles r WHERE NOT EXISTS(SELECT 1 FROM dbo.APP_USER u WHERE u.staff_number=r.staff_number)
   AND NOT EXISTS(SELECT 1 FROM @Staff s WHERE s.staff_number=r.staff_number)
 UNION ALL SELECT N'UserRoles',r.entry,N'role_code',CONCAT(N'UserRoles entry ',r.entry,N' (',r.staff_number,N'): unknown role ',r.role_code,N'. Use TEACHER, HOD, DIRECTOR or DATA_CELL.')
 FROM @Roles r WHERE NOT EXISTS(SELECT 1 FROM dbo.ROLE x WHERE x.role_code=r.role_code)
 UNION ALL SELECT N'UserRoles',r.entry,N'department_code',CONCAT(N'UserRoles entry ',r.entry,N' (',r.staff_number,N'): unknown department code ',r.department_code,N'.')
 FROM @Roles r WHERE NULLIF(r.department_code,N'') IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Departments d WHERE d.department_code=r.department_code)
 UNION ALL SELECT N'CourseExams',CONVERT(int,j.[key])+1,N'configured_by_staff_number',CONCAT(N'CourseExams entry ',CONVERT(int,j.[key])+1,N' (',c.course_code,N'): unknown configured_by_staff_number ',c.configured_by_staff_number,N'.')
 FROM OPENJSON(@Workbook,'$.CourseExams') j CROSS APPLY OPENJSON(j.value) WITH(course_code nvarchar(400),configured_by_staff_number nvarchar(400)) c
 WHERE NULLIF(c.configured_by_staff_number,N'') IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.APP_USER u WHERE u.staff_number=c.configured_by_staff_number)
   AND NOT EXISTS(SELECT 1 FROM @Staff s WHERE s.staff_number=c.configured_by_staff_number);
 IF EXISTS(SELECT 1 FROM @Errors) THROW 51010,'Workbook rows need correction.',1;

 INSERT dbo.IMPORT_BATCH(file_asset_id,imported_by_user_id,import_status,rows_added,rows_updated,rows_failed,started_at)
 VALUES(@FileId,@ActorId,'PENDING',0,0,0,SYSUTCDATETIME());
 SET @Batch=CONVERT(int,SCOPE_IDENTITY());

 -- Departments: insert new records; existing natural keys keep their values.
 INSERT dbo.DEPARTMENT(department_code,department_name)
 SELECT w.department_code,w.department_name FROM OPENJSON(@Workbook,'$.Departments') WITH(department_code nvarchar(max), department_name nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.DEPARTMENT a WHERE a.department_code=w.department_code);
 SET @Count+=@@ROWCOUNT;

 IF EXISTS(SELECT 1 FROM OPENJSON(@Workbook,'$.Staff') WITH(department_code nvarchar(40)) w WHERE w.department_code IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.DEPARTMENT WHERE department_code=w.department_code))
 THROW 51010,'Staff: unknown department code.',1;
 -- Programs: insert new records; existing natural keys keep their values.
 INSERT dbo.PROGRAM(department_id,program_code,program_name)
 SELECT (SELECT department_id FROM dbo.DEPARTMENT WHERE department_code=w.department_code),w.program_code,w.program_name FROM OPENJSON(@Workbook,'$.Programs') WITH(department_code nvarchar(max), program_code nvarchar(max), program_name nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.PROGRAM a WHERE a.program_code=w.program_code);
 SET @Count+=@@ROWCOUNT;

 -- Sessions: insert new records; existing natural keys keep their values.
 INSERT dbo.ACADEMIC_SESSION(session_name,starts_on,ends_on)
 SELECT w.session_name,w.starts_on,w.ends_on FROM OPENJSON(@Workbook,'$.Sessions') WITH(session_name nvarchar(max), starts_on date, ends_on date) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.ACADEMIC_SESSION a WHERE a.session_name=w.session_name);
 SET @Count+=@@ROWCOUNT;

 -- Staff: insert new records; existing natural keys keep their values.
 INSERT dbo.APP_USER(staff_number,full_name,email,phone_number,designation,home_department_id,is_active,password_hash)
 SELECT w.staff_number,w.full_name,w.email,w.phone_number,w.designation,(SELECT department_id FROM dbo.DEPARTMENT WHERE department_code=w.department_code),COALESCE(w.is_active,1),
 (SELECT h.password_hash FROM OPENJSON(@Workbook,'$.Accounts') WITH(staff_number nvarchar(200),email nvarchar(256),password_hash nvarchar(256)) h WHERE h.staff_number=w.staff_number AND h.email=w.email AND LEN(h.password_hash)>=30) FROM OPENJSON(@Workbook,'$.Staff') WITH(staff_number nvarchar(max), full_name nvarchar(max), email nvarchar(max), phone_number nvarchar(max), designation nvarchar(max), department_code nvarchar(max), is_active bit) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.APP_USER a WHERE a.staff_number=w.staff_number AND a.email=w.email);
 SET @Count+=@@ROWCOUNT;

 -- Courses: insert new records; existing natural keys keep their values.
 INSERT dbo.COURSE(course_code,course_title,owner_department_id)
 SELECT w.course_code,w.course_title,(SELECT department_id FROM dbo.DEPARTMENT WHERE department_code=w.department_code) FROM OPENJSON(@Workbook,'$.Courses') WITH(course_code nvarchar(max), course_title nvarchar(max), department_code nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.COURSE a WHERE a.course_code=w.course_code);
 SET @Count+=@@ROWCOUNT;

 -- ExamCycles: insert new records; existing natural keys keep their values.
 INSERT dbo.EXAM_CYCLE(session_id,exam_type)
 SELECT (SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name),w.exam_type FROM OPENJSON(@Workbook,'$.ExamCycles') WITH(session_name nvarchar(max), exam_type nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CYCLE a WHERE a.session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND a.exam_type=w.exam_type);
 SET @Count+=@@ROWCOUNT;

 -- Sections: insert new records; existing natural keys keep their values.
 INSERT dbo.SECTION(program_id,session_id,semester_number,section_name)
 SELECT (SELECT program_id FROM dbo.PROGRAM WHERE program_code=w.program_code),(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name),w.semester_number,w.section_name FROM OPENJSON(@Workbook,'$.Sections') WITH(program_code nvarchar(max), session_name nvarchar(max), semester_number int, section_name nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.SECTION a WHERE a.section_id=(SELECT section_id FROM dbo.SECTION WHERE program_id=(SELECT program_id FROM dbo.PROGRAM WHERE program_code=w.program_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND semester_number=w.semester_number AND section_name=w.section_name));
 SET @Count+=@@ROWCOUNT;

 -- Workbook role rows are requests. Data Cell may provision normal teacher access.
 -- The Director-controlled role API remains the only route to new privileged grants.
 IF EXISTS(SELECT 1 FROM OPENJSON(@Workbook,'$.UserRoles') WITH(role_code nvarchar(40),staff_number nvarchar(200)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.ROLE WHERE role_code=w.role_code) OR NOT EXISTS(SELECT 1 FROM dbo.APP_USER WHERE staff_number=w.staff_number))
 THROW 51010,'UserRoles: unknown staff or role.',1;

 -- UserRoles: insert new records; existing natural keys keep their values.
 INSERT dbo.USER_ROLE(user_id,role_id,department_id,valid_from)
 SELECT (SELECT user_id FROM dbo.APP_USER WHERE staff_number=w.staff_number),(SELECT role_id FROM dbo.ROLE WHERE role_code=w.role_code),(SELECT department_id FROM dbo.DEPARTMENT WHERE department_code=w.department_code),COALESCE(w.valid_from,DATEADD(second,DATEDIFF(second,'20000101',SYSUTCDATETIME()),CONVERT(datetime2(0),'20000101'))) FROM OPENJSON(@Workbook,'$.UserRoles') WITH(staff_number nvarchar(max), role_code nvarchar(max), department_code nvarchar(max), valid_from datetime2(0)) w
 WHERE w.role_code='TEACHER' AND NOT EXISTS(SELECT 1 FROM dbo.USER_ROLE a WHERE a.user_id=(SELECT user_id FROM dbo.APP_USER WHERE staff_number=w.staff_number) AND a.role_id=(SELECT role_id FROM dbo.ROLE WHERE role_code=w.role_code) AND ISNULL(a.department_id,0)=ISNULL((SELECT department_id FROM dbo.DEPARTMENT WHERE department_code=w.department_code),0) AND a.valid_until IS NULL);
 SET @Count+=@@ROWCOUNT;

 ;WITH outlines AS (
 SELECT course_code,version_number FROM OPENJSON(@Workbook,'$.Topics') WITH(course_code nvarchar(40),version_number int)
 UNION SELECT course_code,version_number FROM OPENJSON(@Workbook,'$.CLOs') WITH(course_code nvarchar(40),version_number int)
 UNION SELECT course_code,outline_version FROM OPENJSON(@Workbook,'$.Offerings') WITH(course_code nvarchar(40),outline_version int)
 )
 INSERT dbo.COURSE_OUTLINE(course_id,version_number,published_at) SELECT (SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code),w.version_number,SYSUTCDATETIME() FROM outlines w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.COURSE_OUTLINE WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND version_number=w.version_number);
 SET @Count+=@@ROWCOUNT;

 SELECT IDENTITY(int,1,1) AS row_id,(SELECT outline_id FROM dbo.COURSE_OUTLINE WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND version_number=w.version_number) AS outline_id,w.topic_title,NULLIF(w.parent_topic_title,'') AS parent_title,w.week_number,w.sort_order
 INTO #topics FROM OPENJSON(@Workbook,'$.Topics') WITH(course_code nvarchar(40),version_number int,topic_title nvarchar(200),parent_topic_title nvarchar(200),week_number int,sort_order int) w;

 WHILE EXISTS(SELECT 1 FROM #topics)
 BEGIN
    SELECT x.row_id,x.outline_id,x.topic_title,x.week_number,x.sort_order,p.topic_id AS parent_id INTO #ready
    FROM #topics x LEFT JOIN dbo.TOPIC p ON p.outline_id=x.outline_id AND p.topic_title=x.parent_title
    WHERE x.parent_title IS NULL OR p.topic_id IS NOT NULL;
    IF NOT EXISTS(SELECT 1 FROM #ready) THROW 51010,'Topics: unknown parent or circular reference.',1;
    IF EXISTS(SELECT 1 FROM #ready GROUP BY row_id HAVING COUNT(*)>1) THROW 51010,'Topics: ambiguous parent title.',1;
    INSERT dbo.TOPIC(outline_id,topic_title,week_number,parent_topic_id,sort_order)
    SELECT r.outline_id,r.topic_title,r.week_number,r.parent_id,COALESCE(r.sort_order,1) FROM #ready r WHERE NOT EXISTS(
      SELECT 1 FROM dbo.TOPIC t WHERE t.outline_id=r.outline_id AND t.topic_title=r.topic_title AND ISNULL(t.parent_topic_id,0)=ISNULL(r.parent_id,0));
    SET @Count+=@@ROWCOUNT;
    DELETE x FROM #topics x JOIN #ready r ON r.row_id=x.row_id;
    DROP TABLE #ready;
 END;

 -- CLOs: insert new records; existing natural keys keep their values.
 INSERT dbo.CLO(outline_id,clo_code,clo_statement)
 SELECT (SELECT outline_id FROM dbo.COURSE_OUTLINE WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND version_number=w.version_number),w.clo_code,w.clo_statement FROM OPENJSON(@Workbook,'$.CLOs') WITH(course_code nvarchar(max), version_number int, clo_code nvarchar(max), clo_statement nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.CLO a WHERE a.outline_id=(SELECT outline_id FROM dbo.COURSE_OUTLINE WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND version_number=w.version_number) AND a.clo_code=w.clo_code);
 SET @Count+=@@ROWCOUNT;

 -- Offerings: insert new records; existing natural keys keep their values.
 INSERT dbo.COURSE_OFFERING(course_id,outline_id,session_id,lead_department_id)
 SELECT (SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code),(SELECT outline_id FROM dbo.COURSE_OUTLINE WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND version_number=w.outline_version),(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name),(SELECT department_id FROM dbo.DEPARTMENT WHERE department_code=w.lead_department_code) FROM OPENJSON(@Workbook,'$.Offerings') WITH(course_code nvarchar(max), session_name nvarchar(max), lead_department_code nvarchar(max), outline_version int) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.COURSE_OFFERING a WHERE a.offering_id=(SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)));
 SET @Count+=@@ROWCOUNT;

 IF EXISTS(SELECT 1 FROM OPENJSON(@Workbook,'$.OfferingSections') WITH(course_code nvarchar(40),session_name nvarchar(200),program_code nvarchar(40),semester_number int,section_name nvarchar(200),staff_number nvarchar(200)) w
 JOIN dbo.COURSE c ON c.course_code=w.course_code JOIN dbo.ACADEMIC_SESSION se ON se.session_name=w.session_name JOIN dbo.COURSE_OFFERING o ON o.course_id=c.course_id AND o.session_id=se.session_id
 JOIN dbo.PROGRAM pr ON pr.program_code=w.program_code JOIN dbo.SECTION sec ON sec.program_id=pr.program_id AND sec.session_id=se.session_id AND sec.semester_number=w.semester_number AND sec.section_name=w.section_name
  WHERE EXISTS(SELECT 1 FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) WHERE ce.offering_id=o.offering_id AND ce.scope_locked_at IS NOT NULL) AND NOT EXISTS(SELECT 1 FROM dbo.OFFERING_SECTION a WHERE a.offering_id=o.offering_id AND a.section_id=sec.section_id)) THROW 51010,'Coverage is frozen for this offering.',1;
 -- OfferingSections: insert new records; existing natural keys keep their values.
 INSERT dbo.OFFERING_SECTION(offering_id,section_id)
 SELECT (SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)),(SELECT section_id FROM dbo.SECTION WHERE program_id=(SELECT program_id FROM dbo.PROGRAM WHERE program_code=w.program_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND semester_number=w.semester_number AND section_name=w.section_name) FROM OPENJSON(@Workbook,'$.OfferingSections') WITH(course_code nvarchar(max), session_name nvarchar(max), program_code nvarchar(max), semester_number int, section_name nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.OFFERING_SECTION a WHERE a.offering_id=(SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)) AND a.section_id=(SELECT section_id FROM dbo.SECTION WHERE program_id=(SELECT program_id FROM dbo.PROGRAM WHERE program_code=w.program_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND semester_number=w.semester_number AND section_name=w.section_name));
 SET @Count+=@@ROWCOUNT;

 IF EXISTS(SELECT 1 FROM OPENJSON(@Workbook,'$.Teaching') WITH(course_code nvarchar(40),session_name nvarchar(200),program_code nvarchar(40),semester_number int,section_name nvarchar(200),staff_number nvarchar(200)) w
 JOIN dbo.COURSE c ON c.course_code=w.course_code JOIN dbo.ACADEMIC_SESSION se ON se.session_name=w.session_name JOIN dbo.COURSE_OFFERING o ON o.course_id=c.course_id AND o.session_id=se.session_id
 JOIN dbo.PROGRAM pr ON pr.program_code=w.program_code JOIN dbo.SECTION sec ON sec.program_id=pr.program_id AND sec.session_id=se.session_id AND sec.semester_number=w.semester_number AND sec.section_name=w.section_name
  JOIN dbo.OFFERING_SECTION os ON os.offering_id=o.offering_id AND os.section_id=sec.section_id JOIN dbo.APP_USER u ON u.staff_number=w.staff_number  WHERE EXISTS(SELECT 1 FROM dbo.COURSE_EXAM ce WITH(UPDLOCK,HOLDLOCK) WHERE ce.offering_id=o.offering_id AND ce.scope_locked_at IS NOT NULL) AND NOT EXISTS(SELECT 1 FROM dbo.TEACHING_ASSIGNMENT a WHERE a.offering_section_id=os.offering_section_id AND a.teacher_user_id=u.user_id AND a.ends_at IS NULL)) THROW 51010,'Coverage is frozen for this offering.',1;
 -- Teaching: insert new records; existing natural keys keep their values.
 INSERT dbo.TEACHING_ASSIGNMENT(offering_section_id,teacher_user_id,starts_at)
 SELECT (SELECT offering_section_id FROM dbo.OFFERING_SECTION WHERE offering_id=(SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)) AND section_id=(SELECT section_id FROM dbo.SECTION WHERE program_id=(SELECT program_id FROM dbo.PROGRAM WHERE program_code=w.program_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND semester_number=w.semester_number AND section_name=w.section_name)),(SELECT user_id FROM dbo.APP_USER WHERE staff_number=w.staff_number),COALESCE(w.starts_at,DATEADD(second,DATEDIFF(second,'20000101',SYSUTCDATETIME()),CONVERT(datetime2(0),'20000101'))) FROM OPENJSON(@Workbook,'$.Teaching') WITH(course_code nvarchar(max), session_name nvarchar(max), program_code nvarchar(max), semester_number int, section_name nvarchar(max), staff_number nvarchar(max), starts_at datetime2(0)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.TEACHING_ASSIGNMENT a WHERE a.offering_section_id=(SELECT offering_section_id FROM dbo.OFFERING_SECTION WHERE offering_id=(SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)) AND section_id=(SELECT section_id FROM dbo.SECTION WHERE program_id=(SELECT program_id FROM dbo.PROGRAM WHERE program_code=w.program_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND semester_number=w.semester_number AND section_name=w.section_name)) AND a.teacher_user_id=(SELECT user_id FROM dbo.APP_USER WHERE staff_number=w.staff_number) AND a.ends_at IS NULL);
 SET @Count+=@@ROWCOUNT;

 -- CourseExams: insert new records; existing natural keys keep their values.
 INSERT dbo.COURSE_EXAM(offering_id,exam_cycle_id,required_marks,duration_minutes,configured_by_user_id)
 SELECT (SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)),(SELECT exam_cycle_id FROM dbo.EXAM_CYCLE WHERE session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND exam_type=w.exam_type),w.required_marks,w.duration_minutes,COALESCE((SELECT user_id FROM dbo.APP_USER WHERE staff_number=NULLIF(w.configured_by_staff_number,N'')),@ActorId) FROM OPENJSON(@Workbook,'$.CourseExams') WITH(course_code nvarchar(max), session_name nvarchar(max), exam_type nvarchar(max), required_marks decimal(10,2), duration_minutes int, configured_by_staff_number nvarchar(max)) w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.COURSE_EXAM a WHERE a.offering_id=(SELECT offering_id FROM dbo.COURSE_OFFERING WHERE course_id=(SELECT course_id FROM dbo.COURSE WHERE course_code=w.course_code) AND session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name)) AND a.exam_cycle_id=(SELECT exam_cycle_id FROM dbo.EXAM_CYCLE WHERE session_id=(SELECT session_id FROM dbo.ACADEMIC_SESSION WHERE session_name=w.session_name) AND exam_type=w.exam_type));
 SET @Count+=@@ROWCOUNT;

 UPDATE dbo.IMPORT_BATCH SET rows_added=@Count,import_status='COMPLETED',completed_at=SYSUTCDATETIME() WHERE import_batch_id=@Batch;
 END;
 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
  -- Nothing from the workbook was kept. Record why, as import row errors, then report it.
  IF ERROR_NUMBER()=51010 AND @FileOk=1
  BEGIN
     IF NOT EXISTS(SELECT 1 FROM @Errors)
        INSERT @Errors(sheet_name,row_number,column_name,error_message) VALUES(N'Workbook',1,NULL,LEFT(ERROR_MESSAGE(),1000));
     BEGIN TRANSACTION;
     INSERT dbo.IMPORT_BATCH(file_asset_id,imported_by_user_id,import_status,rows_added,rows_updated,rows_failed,started_at,completed_at)
     VALUES(@FileId,@ActorId,'FAILED',0,0,(SELECT COUNT(*) FROM @Errors),SYSUTCDATETIME(),SYSUTCDATETIME());
     SET @Batch=CONVERT(int,SCOPE_IDENTITY());
     INSERT dbo.IMPORT_ERROR(import_batch_id,sheet_name,row_number,column_name,error_message)
     SELECT @Batch,sheet_name,row_number,column_name,error_message FROM @Errors ORDER BY error_id;
     COMMIT TRANSACTION;
     SELECT TOP(1) @Msg=error_message FROM @Errors ORDER BY error_id;
     SET @Msg=CONCAT(N'Workbook not published; nothing was saved. ',(SELECT COUNT(*) FROM @Errors),
        N' problem(s) recorded in import #',@Batch,N'. First: ',@Msg);
     THROW 51010,@Msg,1;
  END;
  THROW;
 END CATCH;
 -- Same two result sets, names and types for the first publish and for every retry.
 SELECT CONVERT(int,@Batch) AS import_batch_id,CONVERT(int,@Count) AS records_added;
 SELECT staff_number,role_code,department_code FROM OPENJSON(@Workbook,'$.UserRoles') WITH(staff_number nvarchar(200),role_code nvarchar(40),department_code nvarchar(40))
 WHERE role_code<>'TEACHER';
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'014_AcademicWorkbook.sql',196); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RequireWorkbookImporter @ActorId int AS
BEGIN
 SET NOCOUNT ON; EXEC dbo.usp_RequireRole @ActorId,'DATA_CELL';
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'014_AcademicWorkbook.sql',197); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_RequireWorkbookImporter TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_PublishAcademicWorkbook TO biit_api_executor;
COMMIT;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'014_AcademicWorkbook.sql',198); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 015_ErrorLog.sql
   ===================================================================== */
-- General application error log. Matches the backend EF model Models/ErrorLog.cs and
-- BiitDbContext (table ERROR_LOG). Workbook row problems stay in IMPORT_ERROR.
IF OBJECT_ID(N'dbo.ERROR_LOG',N'U') IS NULL
CREATE TABLE dbo.ERROR_LOG (
    error_log_id   bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ERROR_LOG PRIMARY KEY,
    error_source   nvarchar(30)   NOT NULL,
    error_message  nvarchar(max)  NOT NULL,
    stack_trace    nvarchar(max)  NULL,
    procedure_name nvarchar(256)  NULL,
    error_number   int            NULL,
    error_line     int            NULL,
    request_path   nvarchar(1000) NULL,
    trace_id       nvarchar(100)  NULL,
    user_id        int            NULL,   -- no foreign key: an error must be loggable for any caller
    occurred_at    datetime2(3)   NOT NULL CONSTRAINT DF_ERROR_LOG_OccurredAt DEFAULT (SYSUTCDATETIME())
);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ERROR_LOG') AND name=N'IX_ERROR_LOG_OccurredAt')
    CREATE INDEX IX_ERROR_LOG_OccurredAt ON dbo.ERROR_LOG(occurred_at DESC);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ERROR_LOG') AND name=N'IX_ERROR_LOG_TraceId')
    CREATE INDEX IX_ERROR_LOG_TraceId ON dbo.ERROR_LOG(trace_id) WHERE trace_id IS NOT NULL;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'015_ErrorLog.sql',199); SET NOEXEC ON; END;
GO
-- Writes one application error. @ActorId follows the backend convention (SetupProcedures adds it to
-- every call) and is stored as user_id. Inside a CATCH block, omitted values default to ERROR_*().
-- Call it after rolling back a failed transaction; a doomed transaction cannot record anything.
CREATE OR ALTER PROCEDURE dbo.usp_LogError
    @ErrorSource nvarchar(30),
    @ErrorMessage nvarchar(max)=NULL,
    @StackTrace nvarchar(max)=NULL,
    @ProcedureName nvarchar(256)=NULL,
    @ErrorNumber int=NULL,
    @ErrorLine int=NULL,
    @RequestPath nvarchar(1000)=NULL,
    @TraceId nvarchar(100)=NULL,
    @ActorId int=NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF XACT_STATE()=-1 THROW 51990,'Roll back the failed transaction before logging the error.',1;
    INSERT dbo.ERROR_LOG(error_source,error_message,stack_trace,procedure_name,error_number,error_line,request_path,trace_id,user_id)
    OUTPUT inserted.error_log_id
    VALUES(
        COALESCE(NULLIF(LTRIM(RTRIM(@ErrorSource)),N''),N'UNKNOWN'),
        COALESCE(NULLIF(LTRIM(RTRIM(@ErrorMessage)),N''),ERROR_MESSAGE(),N'(no message)'),
        @StackTrace,
        COALESCE(@ProcedureName,ERROR_PROCEDURE()),
        COALESCE(@ErrorNumber,ERROR_NUMBER()),
        COALESCE(@ErrorLine,ERROR_LINE()),
        @RequestPath,
        NULLIF(LTRIM(RTRIM(@TraceId)),N''),
        @ActorId);
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'015_ErrorLog.sql',200); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_LogError TO biit_api_executor;
GRANT EXECUTE ON dbo.usp_LogError TO biit_checker_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'015_ErrorLog.sql',201); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: optional/Indexes.sql
   ===================================================================== */
IF DB_NAME() <> N'BIIT_FYP_PaperSetting' OR
   (DB_NAME() <> N'BIIT_FYP_PaperSetting' AND DB_NAME() NOT LIKE N'BIITTest%')
    THROW 51300,'Wrong target database.',1;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'optional/Indexes.sql',202); SET NOEXEC ON; END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.PAPER_DEADLINE_EXTENSION') AND name='IX_DeadlineExtension_Assignment')
    CREATE INDEX IX_DeadlineExtension_Assignment ON dbo.PAPER_DEADLINE_EXTENSION(assignment_id, extension_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'optional/Indexes.sql',203); SET NOEXEC ON; END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.COMMENT') AND name='IX_Comment_VersionItem')
    CREATE INDEX IX_Comment_VersionItem ON dbo.COMMENT(paper_version_id, paper_item_id, comment_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'optional/Indexes.sql',204); SET NOEXEC ON; END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.QUESTION_ATTACHMENT') AND name='IX_Attachment_QuestionOrder')
    CREATE INDEX IX_Attachment_QuestionOrder ON dbo.QUESTION_ATTACHMENT(question_version_id, display_order, attachment_id);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'optional/Indexes.sql',205); SET NOEXEC ON; END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.NOTIFICATION') AND name='IX_Notification_UserTime')
    CREATE INDEX IX_Notification_UserTime ON dbo.NOTIFICATION(recipient_user_id, created_at DESC, notification_id DESC);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'optional/Indexes.sql',206); SET NOEXEC ON; END;
GO

/* =====================================================================
   Source: 001_DatesheetSessionAndFirstExamDate.sql
   ===================================================================== */
-- =====================================================================================
-- Datesheet = session + first exam date (Phase 2)
-- The Data Cell's datesheet now supplies only the session and the first exam date.
-- The paper submission deadline is two calendar days before the first exam.
-- Smallest change that lets such a datesheet be saved, published and used for deadlines,
-- without inventing course-level EXAM_SCHEDULE rows:
--   1. DATESHEET gets two nullable columns: first_exam_date, submission_due_at (UTC).
--   2. New procedure dbo.usp_SaveDatesheetSessionDraft saves a DRAFT with those two values.
--   3. dbo.usp_PublishDatesheet: the "every course has a schedule row" check is skipped for such a draft.
--   4. dbo.vw_ExamDeadline: uses submission_due_at when present (course-level datesheets unchanged).
-- Safe to run more than once. Existing course-level datesheets keep working exactly as before.
-- =====================================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'001_DatesheetSessionAndFirstExamDate.sql',1); SET NOEXEC ON; END;
GO
IF COL_LENGTH('dbo.DATESHEET', 'first_exam_date') IS NULL
    ALTER TABLE dbo.DATESHEET ADD first_exam_date date NULL;
IF COL_LENGTH('dbo.DATESHEET', 'submission_due_at') IS NULL
    ALTER TABLE dbo.DATESHEET ADD submission_due_at datetime2(0) NULL;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'001_DatesheetSessionAndFirstExamDate.sql',2); SET NOEXEC ON; END;
GO
-- Saves a DRAFT datesheet that carries only the first exam date and the submission deadline.
-- Does NOT change the current exam; dbo.usp_PublishDatesheet (Confirm & Set Current) does that.
CREATE OR ALTER PROCEDURE dbo.usp_SaveDatesheetSessionDraft
@ActorId int,@ExamCycleId int,@FirstExamDate date,@SubmissionDueAt datetime2(0),@ImportBatchId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';
DECLARE @Revision int,@DatesheetId int,@StartsOn date,@EndsOn date;
SELECT @StartsOn=s.starts_on,@EndsOn=s.ends_on FROM dbo.EXAM_CYCLE ec WITH(UPDLOCK,HOLDLOCK)
JOIN dbo.ACADEMIC_SESSION s ON s.session_id=ec.session_id WHERE ec.exam_cycle_id=@ExamCycleId;
IF @StartsOn IS NULL THROW 51021,'Exam cycle does not exist.',1;
IF @FirstExamDate IS NULL OR @FirstExamDate<@StartsOn OR @FirstExamDate>@EndsOn THROW 51021,'The first exam date must fall inside the session.',1;
IF @SubmissionDueAt IS NULL OR @SubmissionDueAt>=CONVERT(datetime2(0),@FirstExamDate) THROW 51021,'The submission deadline must be before the first exam date.',1;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.DATESHEET WHERE exam_cycle_id=@ExamCycleId;
INSERT dbo.DATESHEET(exam_cycle_id,import_batch_id,revision_number,first_exam_date,submission_due_at)
VALUES(@ExamCycleId,@ImportBatchId,@Revision,@FirstExamDate,@SubmissionDueAt);
SET @DatesheetId=CONVERT(int,SCOPE_IDENTITY());
SELECT @DatesheetId AS datesheet_id,@Revision AS revision_number,N'DRAFT' AS status;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'001_DatesheetSessionAndFirstExamDate.sql',3); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_PublishDatesheet

@ActorId int,@DatesheetId int

AS

BEGIN

 SET NOCOUNT ON;

 SET XACT_ABORT ON;

 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;

BEGIN TRANSACTION;

BEGIN TRY

EXEC dbo.usp_RequireRole @ActorId,N'DATA_CELL';

DECLARE @Cycle int,@Previous int,@Status nvarchar(20);

SELECT @Previous=active_datesheet_id FROM dbo.SYSTEM_SETTINGS WITH(UPDLOCK,HOLDLOCK) WHERE settings_id=1;

SELECT @Cycle=exam_cycle_id,@Status=status FROM dbo.DATESHEET WITH(UPDLOCK,HOLDLOCK) WHERE datesheet_id=@DatesheetId;

IF @Cycle IS NULL OR @Status<>N'DRAFT' THROW 51021,'Select an unpublished draft.',1;

-- Course rows are required only for a course-level datesheet. A session datesheet (first exam date + deadline) has none.
IF NOT EXISTS(SELECT 1 FROM dbo.DATESHEET WHERE datesheet_id=@DatesheetId AND first_exam_date IS NOT NULL AND submission_due_at IS NOT NULL)
 AND (NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE WHERE datesheet_id=@DatesheetId) OR EXISTS(SELECT 1 FROM dbo.COURSE_EXAM ce WHERE ce.exam_cycle_id=@Cycle AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_SCHEDULE s WHERE s.datesheet_id=@DatesheetId AND s.course_exam_id=ce.course_exam_id)))
 THROW 51021,'All configured courses must have valid schedule entries.',1;

UPDATE dbo.DATESHEET SET status=N'SUPERSEDED' WHERE exam_cycle_id=@Cycle AND status=N'PUBLISHED';

UPDATE dbo.DATESHEET SET status=N'PUBLISHED',published_by_user_id=@ActorId,published_at=SYSUTCDATETIME() WHERE datesheet_id=@DatesheetId;

UPDATE dbo.SYSTEM_SETTINGS SET active_exam_cycle_id=@Cycle,active_datesheet_id=@DatesheetId,updated_by_user_id=@ActorId,updated_at=SYSUTCDATETIME() WHERE settings_id=1;

INSERT dbo.AUDIT_EVENT(actor_user_id,entity_type,entity_key,action,after_data,occurred_at)

VALUES(@ActorId,N'DATESHEET',CONVERT(nvarchar(200),@DatesheetId),N'PUBLISH_AND_SET_CURRENT',(SELECT @Cycle AS exam_cycle_id,@Previous AS previous_datesheet_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());

UPDATE a SET due_at=d.due_at

FROM dbo.PAPER_ASSIGNMENT a JOIN dbo.PAPER p ON p.paper_id=a.paper_id

JOIN dbo.COURSE_EXAM e ON e.course_exam_id=p.course_exam_id JOIN dbo.vw_ExamDeadline d ON d.exam_cycle_id=e.exam_cycle_id

WHERE a.ended_at IS NULL AND p.workflow_status IN('ASSIGNED','DRAFT','CHANGES_REQUESTED')

AND NOT EXISTS(SELECT 1 FROM dbo.PAPER_DEADLINE_EXTENSION h JOIN dbo.PAPER_ASSIGNMENT prior ON prior.assignment_id=h.assignment_id WHERE prior.paper_id=a.paper_id) AND d.datesheet_id=@DatesheetId;

SELECT * FROM dbo.vw_CurrentExam;

COMMIT TRANSACTION;

END TRY

BEGIN CATCH

 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;

 THROW;

END CATCH;

END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'001_DatesheetSessionAndFirstExamDate.sql',4); SET NOEXEC ON; END;
GO
-- Deadline per published datesheet: the stored submission_due_at for a session datesheet,
-- otherwise (course-level datesheet) two days before the earliest exam start in Pakistan time, as before.
CREATE OR ALTER VIEW dbo.vw_ExamDeadline AS
SELECT d.exam_cycle_id,d.datesheet_id,
    COALESCE(d.submission_due_at,
    DATEADD(day,-2,CONVERT(datetime2(0),MIN(DATEADD(second,DATEDIFF(second,CONVERT(time,'00:00'),s.start_time),
       CONVERT(datetime2(0),s.exam_date))) AT TIME ZONE 'Pakistan Standard Time' AT TIME ZONE 'UTC'))) AS due_at
FROM dbo.DATESHEET d LEFT JOIN dbo.EXAM_SCHEDULE s ON s.datesheet_id=d.datesheet_id
WHERE d.status='PUBLISHED' AND (d.submission_due_at IS NOT NULL OR s.schedule_id IS NOT NULL)
GROUP BY d.exam_cycle_id,d.datesheet_id,d.submission_due_at;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'001_DatesheetSessionAndFirstExamDate.sql',5); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON dbo.usp_SaveDatesheetSessionDraft TO biit_api_executor;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'001_DatesheetSessionAndFirstExamDate.sql',6); SET NOEXEC ON; END;
GO
/* =====================================================================
   Source: 002_QuestionAssignment.sql
   ===================================================================== */
-- =====================================================================================
-- Per-question assignment: the setter gives one question slot of the Full Paper to another
-- teacher of the course, who then writes it.
--   1. New table dbo.QUESTION_ASSIGNMENT.
--   2. New function dbo.fn_NextSortOrder (position numbers skip open assigned slots).
--   3. New procedures dbo.usp_AssignQuestion and dbo.usp_CancelQuestionAssignment.
--   4. dbo.usp_SaveQuestion: the assigned teacher may write and edit that question.
--   5. dbo.usp_MovePaperItem, dbo.usp_ReorderPaperItems, dbo.usp_SetQuestionTrash and
--      dbo.usp_InsertArchiveQuestion: never reuse the position of an open assigned slot.
-- No existing column or row is changed or removed. Safe to run more than once.
-- Run it inside the database to upgrade, for example: sqlcmd -I -d <database> -i <this file>
-- =====================================================================================
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',1); SET NOEXEC ON; END;
GO
IF OBJECT_ID('dbo.QUESTION_ASSIGNMENT','U') IS NULL
CREATE TABLE dbo.QUESTION_ASSIGNMENT (
    question_assignment_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_QUESTION_ASSIGNMENT PRIMARY KEY,
    paper_id int NOT NULL CONSTRAINT FK_QuestionAssignment_Paper REFERENCES dbo.PAPER(paper_id),
    assigned_to_user_id int NOT NULL CONSTRAINT FK_QuestionAssignment_To REFERENCES dbo.APP_USER(user_id),
    assigned_by_user_id int NOT NULL CONSTRAINT FK_QuestionAssignment_By REFERENCES dbo.APP_USER(user_id),
    sort_order int NOT NULL CONSTRAINT CK_QuestionAssignment_Order CHECK (sort_order > 0),
    question_id int NULL CONSTRAINT FK_QuestionAssignment_Question REFERENCES dbo.QUESTION(question_id),
    assigned_at datetime2(0) NOT NULL,
    cancelled_at datetime2(0) NULL,
    CONSTRAINT CK_QuestionAssignment_Closed CHECK (question_id IS NULL OR cancelled_at IS NULL)
);
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',2); SET NOEXEC ON; END;
GO
-- One open (not yet written, not cancelled) assignment per position of a paper.
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE name='UX_QuestionAssignment_OpenSlot' AND object_id=OBJECT_ID('dbo.QUESTION_ASSIGNMENT'))
    CREATE UNIQUE INDEX UX_QuestionAssignment_OpenSlot ON dbo.QUESTION_ASSIGNMENT(paper_id,sort_order)
    WHERE question_id IS NULL AND cancelled_at IS NULL;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',3); SET NOEXEC ON; END;
GO
-- The next free position of a tab. Open assignments hold positions in the Full Paper.
CREATE OR ALTER FUNCTION dbo.fn_NextSortOrder(@VersionId int,@Placement nvarchar(40))
RETURNS int
AS
BEGIN
    DECLARE @Last int=(SELECT COALESCE(MAX(sort_order),0) FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement);
    IF @Placement=N'MAIN'
    BEGIN
        DECLARE @Slot int=(SELECT MAX(a.sort_order) FROM dbo.QUESTION_ASSIGNMENT a JOIN dbo.PAPER_VERSION v ON v.paper_id=a.paper_id
            WHERE v.paper_version_id=@VersionId AND a.question_id IS NULL AND a.cancelled_at IS NULL);
        IF @Slot>@Last SET @Last=@Slot;
    END;
    RETURN @Last+1;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',4); SET NOEXEC ON; END;
GO
-- The setter assigns a new Full Paper position, or changes the teacher of an open one.
CREATE OR ALTER PROCEDURE dbo.usp_AssignQuestion
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@TeacherUserId int,@QuestionAssignmentId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
 BEGIN TRY
 BEGIN TRANSACTION;
 EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
 DECLARE @PaperId int,@ExamId int,@Previous int;
 SELECT @PaperId=p.paper_id,@ExamId=p.course_exam_id FROM dbo.PAPER_VERSION v JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
 EXEC dbo.usp_RequireCurrentExam @ExamId;
 IF @TeacherUserId IS NULL OR @TeacherUserId=@ActorId
    OR NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT WHERE paper_id=@PaperId AND teacher_user_id=@TeacherUserId AND left_at IS NULL)
    THROW 51031,'Choose another teacher of this course.',1;
 IF @QuestionAssignmentId IS NULL
 BEGIN
    INSERT dbo.QUESTION_ASSIGNMENT(paper_id,assigned_to_user_id,assigned_by_user_id,sort_order,assigned_at)
    VALUES(@PaperId,@TeacherUserId,@ActorId,dbo.fn_NextSortOrder(@VersionId,N'MAIN'),SYSUTCDATETIME());
    SET @QuestionAssignmentId=CONVERT(int,SCOPE_IDENTITY());
 END
 ELSE
 BEGIN
    SELECT @Previous=assigned_to_user_id FROM dbo.QUESTION_ASSIGNMENT
    WHERE question_assignment_id=@QuestionAssignmentId AND paper_id=@PaperId AND question_id IS NULL AND cancelled_at IS NULL;
    IF @Previous IS NULL THROW 51031,'This assignment is already closed.',1;
    UPDATE dbo.QUESTION_ASSIGNMENT SET assigned_to_user_id=@TeacherUserId,assigned_by_user_id=@ActorId,assigned_at=SYSUTCDATETIME()
    WHERE question_assignment_id=@QuestionAssignmentId;
 END;
 IF @Previous IS NULL OR @Previous<>@TeacherUserId
    INSERT dbo.NOTIFICATION(recipient_user_id,paper_id,event_type,message_text,created_at)
    VALUES(@TeacherUserId,@PaperId,N'QUESTION_ASSIGNED',N'You have been asked to write a question for a paper.',SYSUTCDATETIME());
 UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
 SELECT @QuestionAssignmentId AS question_assignment_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',5); SET NOEXEC ON; END;
GO
-- The setter removes a question slot that has not been written yet.
CREATE OR ALTER PROCEDURE dbo.usp_CancelQuestionAssignment
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@QuestionAssignmentId int
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
 BEGIN TRY
 BEGIN TRANSACTION;
 EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
 UPDATE a SET cancelled_at=SYSUTCDATETIME() FROM dbo.QUESTION_ASSIGNMENT a JOIN dbo.PAPER_VERSION v ON v.paper_id=a.paper_id
 WHERE v.paper_version_id=@VersionId AND a.question_assignment_id=@QuestionAssignmentId AND a.question_id IS NULL AND a.cancelled_at IS NULL;
 IF @@ROWCOUNT=0 THROW 51031,'This assignment is already closed.',1;
 UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
 SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',6); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SaveQuestion
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Prompt nvarchar(max),@Difficulty nvarchar(40),
@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max),@PaperItemId int=NULL,@Placement nvarchar(40)=N'EXTRA',@ReviewSubmissionId int=NULL,@EditReason nvarchar(500)=NULL,@DelegationId int=NULL,@QuestionAssignmentId int=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
DECLARE @PaperId int,@ExamId int,@Actual binary(8),@Frozen datetime2(0),@QId int,@OldQV int,@NewQV int,@Revision int,@IsSetter bit=0;
DECLARE @SourceVersion int=@VersionId,@SourceQuestion int,@RoleId int,@Slot int;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_RequireDirectorAuthority @ActorId,@DelegationId,@RoleId OUTPUT;
    SELECT @PaperId=p.paper_id,@ExamId=p.course_exam_id FROM dbo.PAPER_REVIEW_VERSION link
    JOIN dbo.PAPER_VERSION v ON v.paper_version_id=link.paper_version_id
    JOIN dbo.PAPER p WITH(UPDLOCK,HOLDLOCK) ON p.paper_id=v.paper_id
    WHERE link.submission_id=@ReviewSubmissionId AND link.paper_version_id=@SourceVersion
      AND v.frozen_at IS NOT NULL AND v.row_version=@ExpectedRowVersion
      AND p.workflow_status IN ('SUBMITTED','HOD_REVIEWED');
    IF @PaperId IS NULL OR EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND paper_version_id>@SourceVersion)
        THROW 51040,'Review revision is stale or closed.',1;
    IF NULLIF(TRIM(@EditReason),'') IS NULL THROW 51031,'Explain the revision.',1;
    SELECT @SourceQuestion=question_version_id FROM dbo.PAPER_ITEM
    WHERE paper_version_id=@SourceVersion AND paper_item_id=@PaperItemId AND placement<>'TRASH';
    IF @SourceQuestion IS NULL THROW 51031,'Select an item from the reviewed version.',1;
    INSERT dbo.PAPER_VERSION(paper_id,revision_number,based_on_version_id,created_by_user_id,created_at,
        revision_reason,instructions,content_hash,required_marks_snapshot,duration_minutes_snapshot)
    SELECT paper_id,revision_number+1,@SourceVersion,@ActorId,SYSUTCDATETIME(),@EditReason,instructions,
        'DRAFT',required_marks_snapshot,duration_minutes_snapshot FROM dbo.PAPER_VERSION WHERE paper_version_id=@SourceVersion;
    SET @VersionId=CONVERT(int,SCOPE_IDENTITY());
    INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order,display_number)
    SELECT @VersionId,question_version_id,placement,sort_order,display_number FROM dbo.PAPER_ITEM WHERE paper_version_id=@SourceVersion AND placement<>'TRASH';
    SELECT @PaperItemId=paper_item_id FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND question_version_id=@SourceQuestion;
    SET @IsSetter=1; -- Is branch mein sirf tasdeeq shuda Director copied item edit karta hai.
END
ELSE
BEGIN
SELECT @PaperId=v.paper_id,@ExamId=p.course_exam_id,@Actual=v.row_version,@Frozen=v.frozen_at FROM dbo.PAPER_VERSION v WITH(UPDLOCK,HOLDLOCK) JOIN dbo.PAPER p ON p.paper_id=v.paper_id WHERE v.paper_version_id=@VersionId;
IF @PaperId IS NULL OR @Frozen IS NOT NULL OR @ExpectedRowVersion IS NULL OR @Actual<>@ExpectedRowVersion THROW 51031,'Draft missing, frozen or stale. Reload.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_VERSION WHERE paper_id=@PaperId AND revision_number>(SELECT revision_number FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId)) THROW 51031,'Only latest draft is editable.',1;
EXEC dbo.usp_RequireCurrentExam @ExamId;
EXEC dbo.usp_RequireRole @ActorId,N'TEACHER';
EXEC dbo.usp_RequireExamAccess @ActorId,@ExamId;
IF NOT EXISTS(SELECT 1 FROM dbo.PAPER_PARTICIPANT WHERE paper_id=@PaperId AND teacher_user_id=@ActorId AND left_at IS NULL) THROW 51031,'Not a paper contributor.',1;
IF EXISTS(SELECT 1 FROM dbo.PAPER_ASSIGNMENT WHERE paper_id=@PaperId AND setter_user_id=@ActorId AND ended_at IS NULL) SET @IsSetter=1;
IF @QuestionAssignmentId IS NOT NULL
BEGIN
 -- The assigned teacher writes the question into its Full Paper position.
 SELECT @Slot=sort_order FROM dbo.QUESTION_ASSIGNMENT WITH(UPDLOCK,HOLDLOCK)
 WHERE question_assignment_id=@QuestionAssignmentId AND paper_id=@PaperId AND assigned_to_user_id=@ActorId AND question_id IS NULL AND cancelled_at IS NULL;
 IF @Slot IS NULL OR @PaperItemId IS NOT NULL THROW 51031,'This question is not assigned to you.',1;
 SET @Placement=N'MAIN';
END
ELSE IF @IsSetter=0 AND @Placement<>N'EXTRA' AND NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id
 JOIN dbo.QUESTION_ASSIGNMENT a ON a.question_id=qv.question_id AND a.assigned_to_user_id=@ActorId AND a.cancelled_at IS NULL
 WHERE i.paper_item_id=@PaperItemId AND i.paper_version_id=@VersionId)
 THROW 51031,'Contributors add extra questions; setter selects MAIN questions.',1;
END;
IF @Placement IS NULL OR @Placement NOT IN('MAIN','EXTRA') THROW 51031,'Choose MAIN or EXTRA.',1;
IF @PaperItemId IS NOT NULL BEGIN
 SELECT @QId=qv.question_id,@OldQV=qv.question_version_id FROM dbo.PAPER_ITEM i JOIN dbo.QUESTION_VERSION qv ON qv.question_version_id=i.question_version_id JOIN dbo.QUESTION q ON q.question_id=qv.question_id
 WHERE i.paper_item_id=@PaperItemId AND i.paper_version_id=@VersionId AND i.placement<>'TRASH' AND (@IsSetter=1 OR (q.author_user_id=@ActorId AND i.placement=N'EXTRA')
  OR EXISTS(SELECT 1 FROM dbo.QUESTION_ASSIGNMENT a WHERE a.question_id=qv.question_id AND a.assigned_to_user_id=@ActorId AND a.cancelled_at IS NULL));
 IF @QId IS NULL THROW 51031,'Question not found or cannot be edited by you.',1;
END;
IF NULLIF(LTRIM(RTRIM(@Prompt)),N'') IS NULL OR ISJSON(@PartsJson)<>1 OR ISJSON(@CloMappingsJson)<>1 THROW 51031,'Prompt, parts JSON and mappings JSON are required.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 VALUES(@VersionId,@NewQV,@Placement,COALESCE(@Slot,dbo.fn_NextSortOrder(@VersionId,@Placement)));
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
 IF @Slot IS NOT NULL UPDATE dbo.QUESTION_ASSIGNMENT SET question_id=@QId WHERE question_assignment_id=@QuestionAssignmentId;
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
IF @ReviewSubmissionId IS NOT NULL
BEGIN
    EXEC dbo.usp_FreezeReviewVersion @VersionId,@ExamId,0;
    INSERT dbo.PAPER_REVIEW_VERSION(submission_id,paper_version_id) VALUES(@ReviewSubmissionId,@VersionId);
    INSERT dbo.AUDIT_EVENT(actor_user_id,delegation_id,entity_type,entity_key,action,before_data,after_data,occurred_at)
    VALUES(@ActorId,@DelegationId,'PAPER_VERSION',CONVERT(nvarchar(200),@VersionId),'DIRECTOR_EDIT',
        (SELECT @SourceVersion AS paper_version_id,@OldQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),
        (SELECT @VersionId AS paper_version_id,@NewQV AS question_version_id FOR JSON PATH,WITHOUT_ARRAY_WRAPPER),SYSUTCDATETIME());
END;
SELECT @VersionId AS paper_version_id,@PaperItemId AS paper_item_id,@NewQV AS question_version_id,row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',7); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_MovePaperItem
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@PaperItemId int,@Placement nvarchar(40)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
IF @Placement NOT IN(N'MAIN',N'EXTRA') THROW 51031,'Placement must be MAIN or EXTRA.',1;
UPDATE dbo.PAPER_ITEM SET placement=@Placement,sort_order=dbo.fn_NextSortOrder(@VersionId,@Placement) WHERE paper_item_id=@PaperItemId AND paper_version_id=@VersionId AND placement<>'TRASH';
IF @@ROWCOUNT=0 THROW 51031,'Paper item not found.',1;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',8); SET NOEXEC ON; END;
GO
-- Drag/drop reorder: submit all tab item IDs in their desired order. Returns new concurrency token.
CREATE OR ALTER PROCEDURE dbo.usp_ReorderPaperItems
@ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@Placement nvarchar(40),@OrderJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 51000, 'Call this procedure without an outer transaction.', 1;
BEGIN TRANSACTION;
BEGIN TRY
EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
IF ISJSON(@OrderJson)<>1 THROW 51031,'Order must be a JSON ID array.',1;
IF @Placement IS NULL OR @Placement NOT IN(N'MAIN',N'EXTRA') THROW 51031,'Placement must be MAIN or EXTRA.',1;
DECLARE @Order TABLE(id int PRIMARY KEY,n int UNIQUE);
INSERT @Order SELECT CONVERT(int,value),CONVERT(int,[key])+1 FROM OPENJSON(@OrderJson);
IF (SELECT COUNT(*) FROM @Order)<>(SELECT COUNT(*) FROM dbo.PAPER_ITEM WHERE paper_version_id=@VersionId AND placement=@Placement)
 OR EXISTS(SELECT 1 FROM @Order x WHERE NOT EXISTS(SELECT 1 FROM dbo.PAPER_ITEM WHERE paper_item_id=x.id AND paper_version_id=@VersionId AND placement=@Placement)) THROW 51031,'Supply every item in this tab exactly once.',1;
-- Questions take the free positions in order; open assigned slots keep theirs.
DECLARE @Free TABLE(position int PRIMARY KEY,n int NOT NULL);
INSERT @Free SELECT ROW_NUMBER() OVER(ORDER BY x.n),x.n FROM (SELECT TOP(1000) CONVERT(int,ROW_NUMBER() OVER(ORDER BY (SELECT NULL))) AS n FROM sys.all_objects) x
WHERE @Placement<>N'MAIN' OR NOT EXISTS(SELECT 1 FROM dbo.QUESTION_ASSIGNMENT a JOIN dbo.PAPER_VERSION v ON v.paper_id=a.paper_id
 WHERE v.paper_version_id=@VersionId AND a.sort_order=x.n AND a.question_id IS NULL AND a.cancelled_at IS NULL);
DECLARE @Offset int=dbo.fn_NextSortOrder(@VersionId,@Placement)+1000;
UPDATE dbo.PAPER_ITEM SET sort_order=sort_order+@Offset WHERE paper_version_id=@VersionId AND placement=@Placement;
UPDATE i SET sort_order=f.n,display_number=CONVERT(nvarchar(200),f.n) FROM dbo.PAPER_ITEM i JOIN @Order x ON x.id=i.paper_item_id JOIN @Free f ON f.position=x.n;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
COMMIT TRANSACTION;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',9); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SetQuestionTrash @ActorId int,@VersionId int,@ExpectedRowVersion binary(8),@ItemId int,@Restore bit
AS
BEGIN
 SET NOCOUNT ON;
 -- Checked before XACT_ABORT so a caller-owned transaction is never rolled back here.
 IF @@TRANCOUNT<>0 THROW 51000,'Call this procedure without an outer transaction.',1;
 SET XACT_ABORT ON;
 BEGIN TRY
 BEGIN TRANSACTION;
 EXEC dbo.usp_RequireDraftSetter @ActorId,@VersionId,@ExpectedRowVersion;
 DECLARE @Old nvarchar(40),@New nvarchar(40);
 SELECT @Old=placement FROM dbo.PAPER_ITEM WHERE paper_item_id=@ItemId AND paper_version_id=@VersionId;
 IF @Old IS NULL OR @Restore IS NULL THROW 51031,'Select a question from this draft.',1;
 IF @Restore=1
 BEGIN
    SELECT @New=original_placement FROM dbo.DRAFT_ITEM_TRASH WHERE paper_item_id=@ItemId;
    IF @Old<>'TRASH' OR @New IS NULL THROW 51031,'Select a question from Trash.',1;
    DELETE dbo.DRAFT_ITEM_TRASH WHERE paper_item_id=@ItemId;
 END
 ELSE
 BEGIN
    IF @Old='TRASH' THROW 51031,'Question is already in Trash.',1;
    INSERT dbo.DRAFT_ITEM_TRASH(paper_item_id,original_placement,removed_by_user_id) VALUES(@ItemId,@Old,@ActorId);
    SET @New='TRASH';
 END;
 UPDATE dbo.PAPER_ITEM SET placement=@New,sort_order=dbo.fn_NextSortOrder(@VersionId,@New)
 WHERE paper_item_id=@ItemId;
 UPDATE dbo.PAPER_VERSION SET content_hash='DRAFT' WHERE paper_version_id=@VersionId;
 COMMIT TRANSACTION;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
  THROW;
 END CATCH;
 SELECT row_version FROM dbo.PAPER_VERSION WHERE paper_version_id=@VersionId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',10); SET NOEXEC ON; END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_InsertArchiveQuestion
 @ActorId int,@PaperId int,@ExamId int,@VersionId int,@SourceItem int,@OldQV int,
 @Prompt nvarchar(max),@Difficulty nvarchar(40),@PartsJson nvarchar(max),@CloMappingsJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Placement nvarchar(40)='MAIN',@PaperItemId int,@QId int,@NewQV int,@Revision int;
 IF NULLIF(TRIM(@Prompt),'') IS NULL OR ISNULL(ISJSON(@PartsJson,ARRAY),0)<>1 OR ISNULL(ISJSON(@CloMappingsJson,ARRAY),0)<>1
 THROW 51031,'Check the pasted text, marks, topics and outcomes.',1;
DECLARE @Parts TABLE(k int PRIMARY KEY,parent_k int NULL,kind nvarchar(10) NOT NULL,label nvarchar(200) NOT NULL,body nvarchar(max) NOT NULL,topic int NULL,marks decimal(10,2) NULL,difficulty nvarchar(40) NULL);
INSERT @Parts SELECT k,parent_k,kind,label,body,topic,marks,difficulty FROM OPENJSON(@PartsJson) WITH(k int,parent_k int,kind nvarchar(10),label nvarchar(200),body nvarchar(max),topic int,marks decimal(10,2),difficulty nvarchar(40));
IF NOT EXISTS(SELECT 1 FROM @Parts WHERE kind=N'ITEM') THROW 51031,'At least one mark-bearing ITEM is required.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE k<=0 OR (parent_k IS NOT NULL AND (parent_k>=k OR NOT EXISTS(SELECT 1 FROM @Parts parent WHERE parent.k=p.parent_k AND parent.kind=N'GROUP')))) THROW 51031,'Part keys must be positive; parent GROUP key must precede its child.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'GROUP' AND NOT EXISTS(SELECT 1 FROM @Parts ch WHERE ch.parent_k=p.k)) THROW 51031,'A GROUP needs children.',1;
IF EXISTS(SELECT 1 FROM @Parts p WHERE kind=N'ITEM' AND NOT EXISTS(SELECT 1 FROM dbo.EXAM_COMMON_TOPIC WHERE course_exam_id=@ExamId AND topic_id=p.topic)) THROW 51031,'Questions must use common topics only.',1;
DECLARE @Maps TABLE(k int NULL,exam_clo_id int NOT NULL);
INSERT @Maps SELECT k,exam_clo_id FROM OPENJSON(@CloMappingsJson) WITH(k int,exam_clo_id int);
IF EXISTS(SELECT 1 FROM @Maps m WHERE NOT EXISTS(SELECT 1 FROM dbo.EXAM_CLO WHERE exam_clo_id=m.exam_clo_id AND course_exam_id=@ExamId) OR (k IS NOT NULL AND NOT EXISTS(SELECT 1 FROM @Parts WHERE k=m.k))) THROW 51031,'Invalid part or CLO mapping.',1;
IF @QId IS NULL BEGIN
 INSERT dbo.QUESTION(paper_id,author_user_id,created_at) VALUES(@PaperId,@ActorId,SYSUTCDATETIME()); SET @QId=CONVERT(int,SCOPE_IDENTITY());
END;
SELECT @Revision=COALESCE(MAX(revision_number),0)+1 FROM dbo.QUESTION_VERSION WHERE question_id=@QId;
INSERT dbo.QUESTION_VERSION(question_id,revision_number,prompt_text,difficulty,created_by_user_id,created_at) VALUES(@QId,@Revision,@Prompt,@Difficulty,@ActorId,SYSUTCDATETIME());
SET @NewQV=CONVERT(int,SCOPE_IDENTITY());
-- part_order uses the positive JSON key, making parent links deterministic without cursors.
INSERT dbo.QUESTION_PART(question_version_id,part_kind,difficulty,part_label,part_order,part_text,topic_id,marks)
SELECT @NewQV,kind,difficulty,label,k,body,topic,marks FROM @Parts;
UPDATE child SET parent_part_id=parent.question_part_id FROM dbo.QUESTION_PART child JOIN @Parts p ON p.k=child.part_order
JOIN dbo.QUESTION_PART parent ON parent.question_version_id=@NewQV AND parent.part_order=p.parent_k WHERE child.question_version_id=@NewQV;
INSERT dbo.CLO_MAPPING(question_version_id,question_part_id,exam_clo_id)
SELECT @NewQV,qp.question_part_id,m.exam_clo_id FROM @Maps m LEFT JOIN dbo.QUESTION_PART qp ON qp.question_version_id=@NewQV AND qp.part_order=m.k;
INSERT dbo.QUESTION_ATTACHMENT(question_version_id,question_part_id,file_asset_id,display_order)
SELECT @NewQV,newpart.question_part_id,a.file_asset_id,a.display_order
FROM dbo.QUESTION_ATTACHMENT a LEFT JOIN dbo.QUESTION_PART oldpart ON oldpart.question_part_id=a.question_part_id
LEFT JOIN dbo.QUESTION_PART newpart ON newpart.question_version_id=@NewQV AND newpart.part_order=oldpart.part_order
WHERE a.question_version_id=@OldQV AND (a.question_part_id IS NULL OR newpart.question_part_id IS NOT NULL);
IF @PaperItemId IS NULL BEGIN
 INSERT dbo.PAPER_ITEM(paper_version_id,question_version_id,placement,sort_order)
 VALUES(@VersionId,@NewQV,@Placement,dbo.fn_NextSortOrder(@VersionId,@Placement));
 SET @PaperItemId=CONVERT(int,SCOPE_IDENTITY());
END
ELSE UPDATE dbo.PAPER_ITEM SET question_version_id=@NewQV WHERE paper_item_id=@PaperItemId;
UPDATE dbo.PAPER_VERSION SET content_hash=N'DRAFT' WHERE paper_version_id=@VersionId;
 UPDATE dbo.QUESTION SET source_paper_item_id=@SourceItem WHERE question_id=@QId;
END;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',11); SET NOEXEC ON; END;
GO
GRANT EXECUTE ON OBJECT::dbo.usp_AssignQuestion TO [biit_api_executor];
GRANT EXECUTE ON OBJECT::dbo.usp_CancelQuestionAssignment TO [biit_api_executor];
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'002_QuestionAssignment.sql',12); SET NOEXEC ON; END;
GO

/* ======================= Final verification =======================
   Runs inside the installation transaction. Any problem raises an error,
   which rolls everything back. */
DECLARE @Problems TABLE(problem nvarchar(400) NOT NULL);
DECLARE @Objects TABLE(name sysname NOT NULL, type varchar(2) NOT NULL);
INSERT @Objects(name,type) VALUES
 (N'ACADEMIC_SESSION',N'U'),
 (N'QUESTION_ASSIGNMENT',N'U'),
 (N'APP_USER',N'U'),
 (N'AUDIT_EVENT',N'U'),
 (N'CLO',N'U'),
 (N'CLO_MAPPING',N'U'),
 (N'CLO_MAPPING_CHECK',N'U'),
 (N'COMMENT',N'U'),
 (N'COURSE',N'U'),
 (N'COURSE_EXAM',N'U'),
 (N'COURSE_OFFERING',N'U'),
 (N'COURSE_OUTLINE',N'U'),
 (N'DATESHEET',N'U'),
 (N'DEADLINE_REMINDER',N'U'),
 (N'DEPARTMENT',N'U'),
 (N'DIRECTOR_DELEGATION',N'U'),
 (N'DRAFT_ITEM_TRASH',N'U'),
 (N'ERROR_LOG',N'U'),
 (N'EXAM_CLO',N'U'),
 (N'EXAM_COMMON_TOPIC',N'U'),
 (N'EXAM_CYCLE',N'U'),
 (N'EXAM_SCHEDULE',N'U'),
 (N'FILE_ASSET',N'U'),
 (N'IMPORT_BATCH',N'U'),
 (N'IMPORT_ERROR',N'U'),
 (N'NOTIFICATION',N'U'),
 (N'OFFERING_SECTION',N'U'),
 (N'PAPER',N'U'),
 (N'PAPER_ASSIGNMENT',N'U'),
 (N'PAPER_DEADLINE_EXTENSION',N'U'),
 (N'PAPER_ITEM',N'U'),
 (N'PAPER_MATCH',N'U'),
 (N'PAPER_PARTICIPANT',N'U'),
 (N'PAPER_REVIEW_VERSION',N'U'),
 (N'PAPER_SUBMISSION',N'U'),
 (N'PAPER_TOPIC_CHECK',N'U'),
 (N'PAPER_VERSION',N'U'),
 (N'PAPER_VERSION_COMMON_TOPIC',N'U'),
 (N'PHYSICAL_RECEIPT',N'U'),
 (N'PRINT_EXPORT',N'U'),
 (N'PROGRAM',N'U'),
 (N'QUESTION',N'U'),
 (N'QUESTION_ATTACHMENT',N'U'),
 (N'QUESTION_MATCH',N'U'),
 (N'QUESTION_PART',N'U'),
 (N'QUESTION_REVIEW_VIEW',N'U'),
 (N'QUESTION_VERSION',N'U'),
 (N'REVIEW',N'U'),
 (N'ROLE',N'U'),
 (N'SECTION',N'U'),
 (N'SIMILARITY_RUN',N'U'),
 (N'SYSTEM_SETTINGS',N'U'),
 (N'TEACHER_EXAM_CLO',N'U'),
 (N'TEACHING_ASSIGNMENT',N'U'),
 (N'TOPIC',N'U'),
 (N'TOPIC_CLO',N'U'),
 (N'TOPIC_COVERAGE',N'U'),
 (N'TOPIC_COVERAGE_SUBMISSION',N'U'),
 (N'USER_ROLE',N'U'),
 (N'WISHLIST',N'U'),
 (N'vw_ActiveUserRole',N'V'),
 (N'vw_ApprovedArchive',N'V'),
 (N'vw_ComputedCommonTopic',N'V'),
 (N'vw_CourseExam',N'V'),
 (N'vw_CurrentExam',N'V'),
 (N'vw_DatesheetHistory',N'V'),
 (N'vw_ExamDeadline',N'V'),
 (N'vw_LatestCLOCheck',N'V'),
 (N'vw_PaperList',N'V'),
 (N'vw_PaperVersionSummary',N'V'),
 (N'vw_RequiredCoverage',N'V'),
 (N'usp_AddComment',N'P'),
 (N'usp_AddCourse',N'P'),
 (N'usp_AddCourseOffering',N'P'),
 (N'usp_AddDepartment',N'P'),
 (N'usp_AddExamCycle',N'P'),
 (N'usp_AddOfferingSection',N'P'),
 (N'usp_AddOutlineCLO',N'P'),
 (N'usp_AddOutlineTopic',N'P'),
 (N'usp_AddProgram',N'P'),
 (N'usp_AddQuestionAttachment',N'P'),
 (N'usp_AddSection',N'P'),
 (N'usp_AddSession',N'P'),
 (N'usp_ArchivePaper',N'P'),
 (N'usp_AssignPaperSetter',N'P'),
 (N'usp_AssignTeaching',N'P'),
 (N'usp_AttachDraftFile',N'P'),
 (N'usp_ChangePasswordHash',N'P'),
 (N'usp_CompleteSemanticSimilarity',N'P'),
 (N'usp_ConfigureCourseExam',N'P'),
 (N'usp_CreateOutline',N'P'),
 (N'usp_CreateUser',N'P'),
 (N'usp_EndTeachingAssignment',N'P'),
 (N'usp_EndUserRole',N'P'),
 (N'usp_ExtendPaperDeadline',N'P'),
 (N'usp_FailSimilarityRun',N'P'),
 (N'usp_FinishImport',N'P'),
 (N'usp_FreezeReviewVersion',N'P'),
 (N'usp_GetAcademicLookups',N'P'),
 (N'usp_GetApprovedPrintContent',N'P'),
 (N'usp_GetArchiveSources',N'P'),
 (N'usp_GetCheckingPayload',N'P'),
 (N'usp_GetCoverageWorkspace',N'P'),
 (N'usp_GetCurrentExam',N'P'),
 (N'usp_GetDashboard',N'P'),
 (N'usp_GetDatesheetCourses',N'P'),
 (N'usp_GetDatesheetHistory',N'P'),
 (N'usp_GetDatesheetPreview',N'P'),
 (N'usp_GetDelegations',N'P'),
 (N'usp_GetDraftTrash',N'P'),
 (N'usp_GetImportHistory',N'P'),
 (N'usp_GetLoginRecord',N'P'),
 (N'usp_GetNotifications',N'P'),
 (N'usp_GetPaperDeadlineHistory',N'P'),
 (N'usp_GetPaperVersions',N'P'),
 (N'usp_GetPaperWorkspace',N'P'),
 (N'usp_GetPrintExport',N'P'),
 (N'usp_GetProfile',N'P'),
 (N'usp_GetQuestionAttachments',N'P'),
 (N'usp_GetQuestionReviewStatus',N'P'),
 (N'usp_GetQuestionRevisionHistory',N'P'),
 (N'usp_GetSetterChoices',N'P'),
 (N'usp_GetSimilarityReport',N'P'),
 (N'usp_GetTopicCoverage',N'P'),
 (N'usp_GetWishlist',N'P'),
 (N'usp_GrantDirectorDelegation',N'P'),
 (N'usp_GrantUserRole',N'P'),
 (N'usp_InsertArchiveQuestion',N'P'),
 (N'usp_ListMyCourses',N'P'),
 (N'usp_ListPapers',N'P'),
 (N'usp_LockCommonTopics',N'P'),
 (N'usp_LogError',N'P'),
 (N'usp_MarkNotificationRead',N'P'),
 (N'usp_MarkPaperReceived',N'P'),
 (N'usp_MarkQuestionViewed',N'P'),
 (N'usp_MovePaperItem',N'P'),
 (N'usp_PasteArchiveQuestions',N'P'),
 (N'usp_PreviewArchivePaper',N'P'),
 (N'usp_ProposeExamCLOs',N'P'),
 (N'usp_PublishAcademicWorkbook',N'P'),
 (N'usp_PublishDatesheet',N'P'),
 (N'usp_PublishOutline',N'P'),
 (N'usp_ReadSemanticJob',N'P'),
 (N'usp_RecordPrintExport',N'P'),
 (N'usp_RegisterFile',N'P'),
 (N'usp_RemindPaperSetter',N'P'),
 (N'usp_RemoveQuestionAttachment',N'P'),
 (N'usp_ReorderPaperItems',N'P'),
 (N'usp_RequireCurrentExam',N'P'),
 (N'usp_RequireDirectorAuthority',N'P'),
 (N'usp_RequireDraftSetter',N'P'),
 (N'usp_RequireExamAccess',N'P'),
 (N'usp_RequireQuestionReviewer',N'P'),
 (N'usp_RequireRole',N'P'),
 (N'usp_RequireWorkbookImporter',N'P'),
 (N'usp_ResolveQuestionFeedback',N'P'),
 (N'usp_ReviewCLOMapping',N'P'),
 (N'usp_ReviewPaper',N'P'),
 (N'usp_RevokeDirectorDelegation',N'P'),
 (N'usp_RunExactSimilarity',N'P'),
 (N'usp_SaveCLOCheckResults',N'P'),
 (N'usp_SaveCoverage',N'P'),
 (N'usp_SaveDatesheetDraft',N'P'),
 (N'usp_SavePaperInstructions',N'P'),
 (N'usp_SaveQuestion',N'P'),
 (N'usp_SaveWishlist',N'P'),
 (N'usp_SendDueReminders',N'P'),
 (N'usp_SetExamCLOs',N'P'),
 (N'usp_SetQuestionTrash',N'P'),
 (N'usp_SetStaffActive',N'P'),
 (N'usp_SetWishlistState',N'P'),
 (N'usp_StartImport',N'P'),
 (N'usp_StartPaperRevision',N'P'),
 (N'usp_StartSemanticSimilarity',N'P'),
 (N'usp_SubmitPaper',N'P'),
 (N'usp_UpdateCourseExamSettings',N'P'),
 (N'usp_UpdateOutlineCLO',N'P'),
 (N'usp_UpdateOutlineTopic',N'P'),
 (N'usp_UpdateProfile',N'P'),
 (N'usp_UpdateStaffDetails',N'P'),
 (N'fn_CanAccessExam',N'FN'),
 (N'fn_NextSortOrder',N'FN'),
 (N'usp_AssignQuestion',N'P'),
 (N'usp_CancelQuestionAssignment',N'P'),
 (N'usp_SaveDatesheetSessionDraft',N'P'),
 (N'tr_RegisterSubmittedVersion',N'TR');
INSERT @Problems SELECT CONCAT(N'missing ',o.type,N' dbo.',o.name) FROM @Objects o
WHERE NOT EXISTS(SELECT 1 FROM sys.objects x WHERE x.schema_id=SCHEMA_ID(N'dbo') AND x.name=o.name COLLATE CATALOG_DEFAULT
                 AND RTRIM(x.type)=o.type COLLATE CATALOG_DEFAULT);
INSERT @Problems SELECT CONCAT(N'expected ',e.n,N' objects of type ',e.t,N', found ',
       (SELECT COUNT(*) FROM sys.objects x WHERE RTRIM(x.type)=e.t COLLATE CATALOG_DEFAULT AND x.is_ms_shipped=0))
FROM (VALUES('U',60),('V',11),('P',112),('FN',2),('TR',1)) e(t,n)
WHERE (SELECT COUNT(*) FROM sys.objects x WHERE RTRIM(x.type)=e.t COLLATE CATALOG_DEFAULT AND x.is_ms_shipped=0)<>e.n;

DECLARE @Indexes TABLE(name sysname NOT NULL, table_name sysname NOT NULL);
INSERT @Indexes VALUES
 (N'IX_Attachment_QuestionOrder',N'QUESTION_ATTACHMENT'),
 (N'IX_Comment_VersionItem',N'COMMENT'),
 (N'IX_DeadlineExtension_Assignment',N'PAPER_DEADLINE_EXTENSION'),
 (N'IX_ERROR_LOG_OccurredAt',N'ERROR_LOG'),
 (N'IX_ERROR_LOG_TraceId',N'ERROR_LOG'),
 (N'IX_Notification_UserTime',N'NOTIFICATION'),
 (N'UX_DATESHEET_PublishedCycle',N'DATESHEET'),
 (N'UX_QuestionAssignment_OpenSlot',N'QUESTION_ASSIGNMENT'),
 (N'UX_PAPER_ASSIGNMENT_Current',N'PAPER_ASSIGNMENT'),
 (N'UX_TEACHING_ASSIGNMENT_Current',N'TEACHING_ASSIGNMENT'),
 (N'UX_USER_ROLE_Open',N'USER_ROLE');
INSERT @Problems SELECT CONCAT(N'missing index ',i.name,N' on dbo.',i.table_name) FROM @Indexes i
WHERE NOT EXISTS(SELECT 1 FROM sys.indexes x WHERE x.object_id=OBJECT_ID(N'dbo.'+i.table_name) AND x.name=i.name COLLATE CATALOG_DEFAULT);

DECLARE @Roles TABLE(name sysname NOT NULL);
INSERT @Roles VALUES (N'biit_api_executor'),(N'biit_auth_executor'),(N'biit_checker_executor');
INSERT @Problems SELECT CONCAT(N'missing database role ',r.name) FROM @Roles r
WHERE NOT EXISTS(SELECT 1 FROM sys.database_principals p WHERE p.name=r.name COLLATE CATALOG_DEFAULT AND p.type='R');

DECLARE @Grants TABLE(proc_name sysname NOT NULL, role_name sysname NOT NULL);
INSERT @Grants VALUES
 (N'usp_AddComment',N'biit_api_executor'),
 (N'usp_AddCourse',N'biit_api_executor'),
 (N'usp_AddCourseOffering',N'biit_api_executor'),
 (N'usp_AddDepartment',N'biit_api_executor'),
 (N'usp_AddExamCycle',N'biit_api_executor'),
 (N'usp_AddOfferingSection',N'biit_api_executor'),
 (N'usp_AddOutlineCLO',N'biit_api_executor'),
 (N'usp_AddOutlineTopic',N'biit_api_executor'),
 (N'usp_AddProgram',N'biit_api_executor'),
 (N'usp_AddQuestionAttachment',N'biit_api_executor'),
 (N'usp_AddSection',N'biit_api_executor'),
 (N'usp_AddSession',N'biit_api_executor'),
 (N'usp_ArchivePaper',N'biit_api_executor'),
 (N'usp_AssignPaperSetter',N'biit_api_executor'),
 (N'usp_AssignTeaching',N'biit_api_executor'),
 (N'usp_AttachDraftFile',N'biit_api_executor'),
 (N'usp_ChangePasswordHash',N'biit_api_executor'),
 (N'usp_CompleteSemanticSimilarity',N'biit_checker_executor'),
 (N'usp_ConfigureCourseExam',N'biit_api_executor'),
 (N'usp_CreateOutline',N'biit_api_executor'),
 (N'usp_CreateUser',N'biit_api_executor'),
 (N'usp_EndTeachingAssignment',N'biit_api_executor'),
 (N'usp_EndUserRole',N'biit_api_executor'),
 (N'usp_ExtendPaperDeadline',N'biit_api_executor'),
 (N'usp_FailSimilarityRun',N'biit_checker_executor'),
 (N'usp_FinishImport',N'biit_api_executor'),
 (N'usp_GetAcademicLookups',N'biit_api_executor'),
 (N'usp_GetApprovedPrintContent',N'biit_api_executor'),
 (N'usp_GetArchiveSources',N'biit_api_executor'),
 (N'usp_GetCheckingPayload',N'biit_checker_executor'),
 (N'usp_GetCoverageWorkspace',N'biit_api_executor'),
 (N'usp_GetCurrentExam',N'biit_api_executor'),
 (N'usp_GetDashboard',N'biit_api_executor'),
 (N'usp_GetDatesheetCourses',N'biit_api_executor'),
 (N'usp_GetDatesheetHistory',N'biit_api_executor'),
 (N'usp_GetDatesheetPreview',N'biit_api_executor'),
 (N'usp_GetDelegations',N'biit_api_executor'),
 (N'usp_GetDraftTrash',N'biit_api_executor'),
 (N'usp_GetImportHistory',N'biit_api_executor'),
 (N'usp_GetLoginRecord',N'biit_auth_executor'),
 (N'usp_GetNotifications',N'biit_api_executor'),
 (N'usp_GetPaperDeadlineHistory',N'biit_api_executor'),
 (N'usp_GetPaperVersions',N'biit_api_executor'),
 (N'usp_GetPaperWorkspace',N'biit_api_executor'),
 (N'usp_GetPrintExport',N'biit_api_executor'),
 (N'usp_GetProfile',N'biit_api_executor'),
 (N'usp_GetQuestionAttachments',N'biit_api_executor'),
 (N'usp_GetQuestionReviewStatus',N'biit_api_executor'),
 (N'usp_GetQuestionRevisionHistory',N'biit_api_executor'),
 (N'usp_GetSetterChoices',N'biit_api_executor'),
 (N'usp_GetSimilarityReport',N'biit_api_executor'),
 (N'usp_GetTopicCoverage',N'biit_api_executor'),
 (N'usp_GetWishlist',N'biit_api_executor'),
 (N'usp_GrantDirectorDelegation',N'biit_api_executor'),
 (N'usp_GrantUserRole',N'biit_api_executor'),
 (N'usp_ListMyCourses',N'biit_api_executor'),
 (N'usp_ListPapers',N'biit_api_executor'),
 (N'usp_LockCommonTopics',N'biit_api_executor'),
 (N'usp_LogError',N'biit_api_executor'),
 (N'usp_LogError',N'biit_checker_executor'),
 (N'usp_MarkNotificationRead',N'biit_api_executor'),
 (N'usp_MarkPaperReceived',N'biit_api_executor'),
 (N'usp_MarkQuestionViewed',N'biit_api_executor'),
 (N'usp_MovePaperItem',N'biit_api_executor'),
 (N'usp_PasteArchiveQuestions',N'biit_api_executor'),
 (N'usp_PreviewArchivePaper',N'biit_api_executor'),
 (N'usp_ProposeExamCLOs',N'biit_api_executor'),
 (N'usp_PublishAcademicWorkbook',N'biit_api_executor'),
 (N'usp_PublishDatesheet',N'biit_api_executor'),
 (N'usp_PublishOutline',N'biit_api_executor'),
 (N'usp_ReadSemanticJob',N'biit_checker_executor'),
 (N'usp_RecordPrintExport',N'biit_api_executor'),
 (N'usp_RegisterFile',N'biit_api_executor'),
 (N'usp_RemindPaperSetter',N'biit_api_executor'),
 (N'usp_RemoveQuestionAttachment',N'biit_api_executor'),
 (N'usp_ReorderPaperItems',N'biit_api_executor'),
 (N'usp_RequireWorkbookImporter',N'biit_api_executor'),
 (N'usp_ResolveQuestionFeedback',N'biit_api_executor'),
 (N'usp_ReviewCLOMapping',N'biit_api_executor'),
 (N'usp_ReviewPaper',N'biit_api_executor'),
 (N'usp_RevokeDirectorDelegation',N'biit_api_executor'),
 (N'usp_RunExactSimilarity',N'biit_api_executor'),
 (N'usp_SaveCLOCheckResults',N'biit_checker_executor'),
 (N'usp_SaveCoverage',N'biit_api_executor'),
 (N'usp_SaveDatesheetDraft',N'biit_api_executor'),
 (N'usp_SavePaperInstructions',N'biit_api_executor'),
 (N'usp_SaveQuestion',N'biit_api_executor'),
 (N'usp_SaveWishlist',N'biit_api_executor'),
 (N'usp_SendDueReminders',N'biit_api_executor'),
 (N'usp_SetExamCLOs',N'biit_api_executor'),
 (N'usp_SetQuestionTrash',N'biit_api_executor'),
 (N'usp_SetStaffActive',N'biit_api_executor'),
 (N'usp_SetWishlistState',N'biit_api_executor'),
 (N'usp_StartImport',N'biit_api_executor'),
 (N'usp_StartPaperRevision',N'biit_api_executor'),
 (N'usp_StartSemanticSimilarity',N'biit_api_executor'),
 (N'usp_SubmitPaper',N'biit_api_executor'),
 (N'usp_UpdateCourseExamSettings',N'biit_api_executor'),
 (N'usp_UpdateOutlineCLO',N'biit_api_executor'),
 (N'usp_UpdateOutlineTopic',N'biit_api_executor'),
 (N'usp_UpdateProfile',N'biit_api_executor'),
 (N'usp_UpdateStaffDetails',N'biit_api_executor');
INSERT @Problems SELECT CONCAT(N'missing EXECUTE on dbo.',g.proc_name,N' for ',g.role_name) FROM @Grants g
WHERE NOT EXISTS(SELECT 1 FROM sys.database_permissions p JOIN sys.database_principals r ON r.principal_id=p.grantee_principal_id
                 WHERE p.major_id=OBJECT_ID(N'dbo.'+g.proc_name) AND p.permission_name=N'EXECUTE' AND p.state=N'G' AND r.name=g.role_name COLLATE CATALOG_DEFAULT);
-- Executor roles reach tables only through procedures: no direct table permissions.
INSERT @Problems SELECT CONCAT(N'unexpected ',p.permission_name,N' for ',r.name,N' on ',OBJECT_NAME(p.major_id))
FROM sys.database_permissions p JOIN sys.database_principals r ON r.principal_id=p.grantee_principal_id
WHERE r.name IN (SELECT name COLLATE CATALOG_DEFAULT FROM @Roles) AND (p.class<>1 OR p.permission_name<>N'EXECUTE' OR OBJECTPROPERTY(p.major_id,'IsProcedure')<>1);

-- Required seed rows.
IF (SELECT COUNT(*) FROM dbo.ROLE WHERE role_code IN (N'TEACHER',N'HOD',N'DIRECTOR',N'DATA_CELL'))<>4 OR (SELECT COUNT(*) FROM dbo.ROLE)<>4
    INSERT @Problems VALUES(N'ROLE must hold exactly TEACHER, HOD, DIRECTOR and DATA_CELL');
IF NOT EXISTS(SELECT 1 FROM dbo.SYSTEM_SETTINGS WHERE settings_id=1) OR (SELECT COUNT(*) FROM dbo.SYSTEM_SETTINGS)<>1
    INSERT @Problems VALUES(N'SYSTEM_SETTINGS must hold its single row (settings_id = 1)');

-- Every module compiled with the settings filtered indexes need, and no unresolved references.
INSERT @Problems SELECT CONCAT(N'module ',OBJECT_NAME(object_id),N' was created without QUOTED_IDENTIFIER/ANSI_NULLS ON')
FROM sys.sql_modules WHERE uses_quoted_identifier=0 OR uses_ansi_nulls=0;
INSERT @Problems SELECT DISTINCT CONCAT(N'dbo.',OBJECT_NAME(d.referencing_id),N' refers to missing object ',d.referenced_entity_name)
FROM sys.sql_expression_dependencies d
WHERE d.referenced_id IS NULL AND d.referenced_database_name IS NULL AND d.referenced_schema_name IS NOT NULL
  AND d.referenced_entity_name NOT LIKE N'#%' AND d.is_ambiguous=0;

IF EXISTS(SELECT 1 FROM @Problems)
BEGIN
    DECLARE @List nvarchar(2000)=(SELECT STRING_AGG(CONVERT(nvarchar(max),problem),N'; ') FROM (SELECT TOP(12) problem FROM @Problems) p);
    THROW 51999,@List,1;
END;

-- Recompile every view, function, procedure and trigger against the final schema.
DECLARE @Module nvarchar(600);
DECLARE modules CURSOR LOCAL FAST_FORWARD FOR
    SELECT QUOTENAME(SCHEMA_NAME(o.schema_id))+N'.'+QUOTENAME(o.name) FROM sys.objects o
    JOIN sys.sql_modules m ON m.object_id=o.object_id WHERE o.type IN ('V','FN','P','TR') ORDER BY o.type DESC,o.name;
OPEN modules; FETCH NEXT FROM modules INTO @Module;
WHILE @@FETCH_STATUS=0
BEGIN
    EXEC sys.sp_refreshsqlmodule @Module;
    FETCH NEXT FROM modules INTO @Module;
END;
CLOSE modules; DEALLOCATE modules;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'final verification',207); SET NOEXEC ON; END;
GO
/* =====================================================================
   Seed: the two starting accounts (Director and Data Cell).
   password_hash holds an ASP.NET Core PasswordHasher (Identity V3) hash.
   ===================================================================== */
INSERT dbo.APP_USER(staff_number,full_name,email,password_hash,home_department_id,designation,is_active) VALUES
 (N'PROV-001',N'Director User',N'director@example.com',N'REDACTED-PASSWORD-HASH-PLACEHOLDER',NULL,N'Director',1),
 (N'PROV-010',N'Data Cell User',N'datacell@example.com',N'REDACTED-PASSWORD-HASH-PLACEHOLDER',NULL,N'Data Cell Officer',1);
INSERT dbo.USER_ROLE(user_id,role_id,department_id,valid_from)
SELECT u.user_id,r.role_id,NULL,DATEADD(MINUTE,-1,CONVERT(datetime2(0),SYSUTCDATETIME()))
FROM dbo.APP_USER u
JOIN dbo.ROLE r ON (u.email=N'director@example.com' AND r.role_code=N'DIRECTOR')
                OR (u.email=N'datacell@example.com' AND r.role_code=N'DATA_CELL');
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'seed/users',1); SET NOEXEC ON; END;
GO
IF (SELECT COUNT(*) FROM dbo.APP_USER)<>2 OR (SELECT COUNT(*) FROM dbo.USER_ROLE)<>2
   OR NOT EXISTS(SELECT 1 FROM dbo.USER_ROLE ur JOIN dbo.APP_USER u ON u.user_id=ur.user_id JOIN dbo.ROLE r ON r.role_id=ur.role_id WHERE u.email=N'director@example.com' AND r.role_code=N'DIRECTOR')
   OR NOT EXISTS(SELECT 1 FROM dbo.USER_ROLE ur JOIN dbo.APP_USER u ON u.user_id=ur.user_id JOIN dbo.ROLE r ON r.role_id=ur.role_id WHERE u.email=N'datacell@example.com' AND r.role_code=N'DATA_CELL')
   OR EXISTS(SELECT 1 FROM dbo.APP_USER WHERE LEN(password_hash)<30)
    THROW 51998,'The two starting accounts were not created correctly.',1;
GO
IF @@ERROR<>0 OR @@TRANCOUNT=0 OR DB_NAME()<>N'BIIT_FYP_PaperSetting' BEGIN IF @@TRANCOUNT>0 ROLLBACK TRANSACTION; EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=1; RAISERROR(N'INSTALL STOPPED in %s, batch %d. Every change was rolled back and the remaining batches are skipped. Fix the first error above.',16,1,N'seed/users',2); SET NOEXEC ON; END;
GO
COMMIT TRANSACTION;
EXEC sys.sp_set_session_context @key=N'biit_install_ok',@value=1;
PRINT N'BIIT database [BIIT_FYP_PaperSetting] installed and verified.';
SELECT
    (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0)          AS tables_installed,      -- 60
    (SELECT COUNT(*) FROM sys.views)                                  AS views_installed,       -- 11
    (SELECT COUNT(*) FROM sys.procedures)                             AS procedures_installed,  -- 112
    (SELECT COUNT(*) FROM sys.objects WHERE type IN ('FN','IF','TF')) AS functions_installed,   -- 2
    (SELECT COUNT(*) FROM sys.triggers)                               AS triggers_installed,    -- 1
    (SELECT COUNT(*) FROM dbo.ROLE)                                   AS roles_seeded,          -- 4
    (SELECT COUNT(*) FROM dbo.APP_USER)                               AS users_seeded;          -- 2
GO
SET NOEXEC OFF;
GO
/* ---------- Clean up after a failed or skipped run ---------- */
USE [master];
GO
IF SESSION_CONTEXT(N'biit_install_ok') IS NULL
BEGIN
    IF SESSION_CONTEXT(N'biit_install_created')=1 AND DB_ID(N'BIIT_FYP_PaperSetting') IS NOT NULL
    BEGIN
        ALTER DATABASE [BIIT_FYP_PaperSetting] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
        DROP DATABASE [BIIT_FYP_PaperSetting];
        RAISERROR(N'INSTALL FAILED. The partly created database [BIIT_FYP_PaperSetting] was removed; nothing was kept.',16,1);
    END
    ELSE
        RAISERROR(N'INSTALL NOT COMPLETED. No database was created by this run and nothing was changed.',16,1);
END;
EXEC sys.sp_set_session_context @key=N'biit_install_failed',@value=NULL;
EXEC sys.sp_set_session_context @key=N'biit_install_created',@value=NULL;
EXEC sys.sp_set_session_context @key=N'biit_install_ok',@value=NULL;
SET XACT_ABORT OFF;
GO
