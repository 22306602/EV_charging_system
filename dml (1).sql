-- EV Charging Management System - DML (sample data)
-- Run order: ddl.sql -> plsql_blocks.sql -> dml.sql
-- Triggers create the pending payments automatically.

INSERT INTO roles (role_name) VALUES ('admin');
INSERT INTO roles (role_name) VALUES ('employee');
INSERT INTO roles (role_name) VALUES ('customer');
INSERT INTO roles (role_name) VALUES ('technician');

INSERT INTO garages (name, city, address) VALUES ('Central Garage', 'Trondheim', 'Kongens gate 1');
INSERT INTO garages (name, city, address) VALUES ('Harbor Garage', 'Trondheim', 'Havnegata 12');
INSERT INTO garages (name, city, address) VALUES ('University Garage', 'Trondheim', 'Elgeseter gate 5');

INSERT INTO tariffs (name, price_per_kwh, valid_from) VALUES ('Standard', 0.2500, DATE '2026-01-01');
INSERT INTO tariffs (name, price_per_kwh, valid_from) VALUES ('Night', 0.1500, DATE '2026-01-01');
INSERT INTO tariffs (name, price_per_kwh, valid_from) VALUES ('Fast Charge', 0.4000, DATE '2026-01-01');

INSERT INTO users (role_id, garage_id, username, password_hash, name, email, user_type)
VALUES ((SELECT role_id FROM roles WHERE role_name = 'admin'), NULL, 'admin1', 'placeholder_hash_1', 'System Admin', 'admin@evcharge.com', NULL);
INSERT INTO users (role_id, garage_id, username, password_hash, name, email, user_type)
VALUES ((SELECT role_id FROM roles WHERE role_name = 'employee'), (SELECT garage_id FROM garages WHERE name = 'Central Garage'), 'employee1', 'placeholder_hash_2', 'Erik Hansen', 'erik@evcharge.com', NULL);
INSERT INTO users (role_id, garage_id, username, password_hash, name, email, user_type)
VALUES ((SELECT role_id FROM roles WHERE role_name = 'customer'), (SELECT garage_id FROM garages WHERE name = 'Harbor Garage'), 'customer1', 'placeholder_hash_3', 'Sara Olsen', 'sara@evcharge.com', 'Private');
INSERT INTO users (role_id, garage_id, username, password_hash, name, email, user_type)
VALUES ((SELECT role_id FROM roles WHERE role_name = 'technician'), (SELECT garage_id FROM garages WHERE name = 'University Garage'), 'tech1', 'placeholder_hash_4', 'Lars Berg', 'lars@evcharge.com', NULL);

INSERT INTO chargers (garage_id, charger_type, power_kw, status)
VALUES ((SELECT garage_id FROM garages WHERE name = 'Central Garage'), 'Type2', 22, 'available');
INSERT INTO chargers (garage_id, charger_type, power_kw, status)
VALUES ((SELECT garage_id FROM garages WHERE name = 'Harbor Garage'), 'CCS', 50, 'available');
INSERT INTO chargers (garage_id, charger_type, power_kw, status)
VALUES ((SELECT garage_id FROM garages WHERE name = 'University Garage'), 'CHAdeMO', 50, 'available');

INSERT INTO vehicles (user_id, model, battery_kwh, plate_number)
VALUES ((SELECT user_id FROM users WHERE username = 'customer1'), 'Tesla Model 3', 60, 'EV-1001');
INSERT INTO vehicles (user_id, model, battery_kwh, plate_number)
VALUES ((SELECT user_id FROM users WHERE username = 'customer1'), 'Nissan Leaf', 40, 'EV-1002');

-- Session 1: duration, tariff and cost are filled by trg_sessions_calc;
-- a pending payment is created by trg_sessions_ai_payment
INSERT INTO sessions (user_id, charger_id, vehicle_id, start_time, end_time, energy_kwh)
VALUES (
  (SELECT user_id FROM users WHERE username = 'customer1'),
  (SELECT charger_id FROM chargers WHERE charger_type = 'Type2'),
  (SELECT vehicle_id FROM vehicles WHERE plate_number = 'EV-1001'),
  TIMESTAMP '2026-11-30 18:00:00',
  TIMESTAMP '2026-11-30 20:00:00',
  30
);

-- Procedures (see plsql_blocks.sql)
BEGIN
  sp_create_user('customer', 'customer2', 'placeholder_hash_5', 'Maria Nilsen', 'maria@evcharge.com', 'Shared', NULL);
END;
/

DECLARE
  v_charger_id chargers.charger_id%TYPE;
BEGIN
  SELECT charger_id INTO v_charger_id FROM chargers WHERE charger_type = 'CCS';
  sp_create_session('customer1', v_charger_id, 'EV-1002',
                    TIMESTAMP '2026-12-01 09:00:00',
                    TIMESTAMP '2026-12-01 10:30:00', 20);
  sp_create_session('customer1', v_charger_id, 'EV-1001',
                    TIMESTAMP '2026-12-03 14:00:00',
                    TIMESTAMP '2026-12-03 16:00:00', 40);
END;
/

-- Pay all three sessions (pending -> paid)
BEGIN
  FOR r IN (SELECT session_id FROM payments WHERE status = 'pending') LOOP
    sp_pay_session(r.session_id, 'card');
  END LOOP;
END;
/

-- Maintenance: one resolved record, one open record
INSERT INTO maintenance (charger_id, issue, reported_on, resolved_on, cost)
VALUES ((SELECT charger_id FROM chargers WHERE charger_type = 'CHAdeMO'), 'Connector cable worn out', DATE '2026-11-25', DATE '2026-11-27', 120);

-- Open issue: trigger sets this charger to 'maintenance'
INSERT INTO maintenance (charger_id, issue, reported_on, resolved_on, cost)
VALUES ((SELECT charger_id FROM chargers WHERE charger_type = 'Type2'), 'Display not working', DATE '2026-12-02', NULL, NULL);

COMMIT;

-- ============================================================
-- UPDATE and DELETE demonstrations
-- ============================================================
-- UPDATE: rename a role value / change a tariff price
UPDATE tariffs SET price_per_kwh = 0.2600 WHERE name = 'Standard';
UPDATE tariffs SET price_per_kwh = 0.2500 WHERE name = 'Standard';

-- DELETE: remove a user without sessions (customer2 has none)
DELETE FROM users WHERE username = 'customer2';

COMMIT;
