-- init-postgres.sql — PostgreSQL initialization for Praefect lab
-- This script runs when the PostgreSQL container first starts.
-- It ensures the praefect user has the necessary permissions.

-- Grant all privileges on the praefect_production database to the praefect user
-- (the database and user are created by the POSTGRES_DB/POSTGRES_USER env vars)
GRANT ALL PRIVILEGES ON DATABASE praefect_production TO praefect;

-- Praefect will run its own schema migrations (CREATE TABLE, CREATE INDEX) on
-- first startup. We just need to ensure the user has schema creation rights.
ALTER USER praefect CREATEDB;
