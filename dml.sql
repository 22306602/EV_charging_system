-- EV Charging Management System - DML (sample data)
-- Run the PL/SQL triggers (plsql_blocks.sql) BEFORE the sessions insert.

INSERT INTO roles (role_name) VALUES ('admin');
INSERT INTO roles (role_name) VALUES ('employee');
INSERT INTO roles (role_name) VALUES ('customer');
INSERT INTO roles (role_name) VALUES ('technical_staff');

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
VALUES ((SELECT role_id FROM roles WHERE role_name = 'technical_staff'), (SELECT garage_id FROM garages WHERE name = 'University Garage'), 'tech1', 'placeholder_hash_4', 'Lars Berg', 'lars@evcharge.com', NULL);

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

-- Session: duration, tariff and cost are filled by trigger trg_sessions_calc
INSERT INTO sessions (user_id, charger_id, vehicle_id, start_time, end_time, energy_kwh)
VALUES (
  (SELECT user_id FROM users WHERE username = 'customer1'),
  (SELECT MIN(charger_id) FROM chargers),
  (SELECT vehicle_id FROM vehicles WHERE plate_number = 'EV-1001'),
  TIMESTAMP '2026-11-30 18:00:00',
  TIMESTAMP '2026-11-30 20:00:00',
  30
);

INSERT INTO payments (session_id, amount, method, status, paid_at)
VALUES (
  (SELECT MIN(session_id) FROM sessions),
  (SELECT cost FROM sessions WHERE session_id = (SELECT MIN(session_id) FROM sessions)),
  'card', 'paid', TIMESTAMP '2026-11-30 20:05:00'
);

INSERT INTO maintenance (charger_id, issue, reported_on, resolved_on, cost)
VALUES ((SELECT MAX(charger_id) FROM chargers), 'Connector cable worn out', DATE '2026-11-25', DATE '2026-11-27', 120);

-- Trigger trg_maintenance_status sets this charger to 'maintenance'
INSERT INTO maintenance (charger_id, issue, reported_on, resolved_on, cost)
VALUES ((SELECT MIN(charger_id) FROM chargers), 'Display not working', DATE '2026-12-02', NULL, NULL);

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
END;
/

COMMIT;
