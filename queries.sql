-- ============================================================
-- EV Charging Management System - SQL Queries
-- Course: CMPE344 Database Management Systems and Programming II
-- Database: Oracle Database Free (schema EV_APP)
-- ============================================================


-- Query 1: Users with their vehicles (JOIN)
SELECT u.username, u.name AS owner, v.model, v.plate_number, v.battery_kwh
FROM users u
JOIN vehicles v ON v.user_id = u.user_id
ORDER BY u.username, v.model;


-- Query 2: Number of chargers per garage and status (JOIN, GROUP BY, COUNT)
SELECT g.name AS garage, c.status, COUNT(*) AS total_chargers
FROM garages g
JOIN chargers c ON c.garage_id = g.garage_id
GROUP BY g.name, c.status
ORDER BY g.name, c.status;


-- Query 3: Total energy and revenue per garage (LEFT JOIN, SUM, GROUP BY)
SELECT g.name AS garage,
       COUNT(s.session_id) AS total_sessions,
       NVL(SUM(s.energy_kwh), 0) AS total_energy_kwh,
       NVL(SUM(s.cost), 0) AS total_cost
FROM garages g
LEFT JOIN chargers c ON c.garage_id = g.garage_id
LEFT JOIN sessions s ON s.charger_id = c.charger_id
GROUP BY g.name
ORDER BY total_energy_kwh DESC;


-- Query 4: Average charging cost per user (JOIN, AVG, COUNT, SUM)
SELECT u.username, u.name,
       COUNT(s.session_id) AS total_sessions,
       ROUND(AVG(s.cost), 2) AS avg_cost,
       SUM(s.cost) AS total_cost
FROM users u
JOIN sessions s ON s.user_id = u.user_id
GROUP BY u.username, u.name
ORDER BY avg_cost DESC;


-- Query 5: Sessions with above-average energy use (SUBQUERY)
SELECT s.session_id, u.username, g.name AS garage, s.energy_kwh, s.cost
FROM sessions s
JOIN users u ON u.user_id = s.user_id
JOIN chargers c ON c.charger_id = s.charger_id
JOIN garages g ON g.garage_id = c.garage_id
WHERE s.energy_kwh > (SELECT AVG(energy_kwh) FROM sessions)
ORDER BY s.energy_kwh DESC;


-- Query 6: Most-used chargers (JOIN, COUNT, SUM, GROUP BY, ORDER BY)
SELECT c.charger_id, c.charger_type, g.name AS garage,
       COUNT(s.session_id) AS total_sessions,
       NVL(SUM(s.energy_kwh), 0) AS total_energy_kwh
FROM chargers c
JOIN garages g ON g.garage_id = c.garage_id
LEFT JOIN sessions s ON s.charger_id = c.charger_id
GROUP BY c.charger_id, c.charger_type, g.name
ORDER BY total_sessions DESC, total_energy_kwh DESC;


-- Query 7: Full charging history (5-table JOIN)
SELECT s.session_id, u.username, v.model, c.charger_type, g.name AS garage,
       s.start_time, s.duration_hours, s.energy_kwh, s.cost
FROM sessions s
JOIN users u ON u.user_id = s.user_id
JOIN vehicles v ON v.vehicle_id = s.vehicle_id
JOIN chargers c ON c.charger_id = s.charger_id
JOIN garages g ON g.garage_id = c.garage_id
ORDER BY s.start_time DESC;
