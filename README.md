A database-driven web application for managing electric vehicle charging in smart cities, built for the CMPE344 Database Management Systems and Programming II course at Cyprus International University.

The system uses an Oracle Database with 9 tables (roles, garages, tariffs, users, chargers, vehicles, sessions, payments and maintenance). It includes 7 SQL queries and 5 PL/SQL blocks: 2 triggers, 1 function and 2 procedures. The triggers calculate charging cost automatically and update a charger's status when maintenance is reported or resolved.

The web interface is built with Python Flask and Bootstrap. It has a login with hashed passwords and role-based access (admin, employee, customer, technical staff), plus screens to create, view, update and delete chargers, vehicles, tariffs, maintenance records, garages and users.

Repository contents: ddl.sql (tables), dml.sql (sample data), plsql_blocks.sql (triggers, function, procedures), queries.sql (SQL queries) and the Flask application code
