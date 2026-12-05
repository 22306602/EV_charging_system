-- EV Charging Management System - PL/SQL blocks
-- 5 triggers, 3 functions, 5 procedures

-- TRIGGER: calculates duration, picks tariff, calculates cost
CREATE OR REPLACE TRIGGER trg_sessions_calc
BEFORE INSERT OR UPDATE ON sessions
FOR EACH ROW
DECLARE
  v_tariff_id tariffs.tariff_id%TYPE;
  v_price     tariffs.price_per_kwh%TYPE;
BEGIN
  :NEW.duration_hours := ROUND((CAST(:NEW.end_time AS DATE) - CAST(:NEW.start_time AS DATE)) * 24, 2);

  v_tariff_id := :NEW.tariff_id;
  IF v_tariff_id IS NULL THEN
    SELECT tariff_id INTO v_tariff_id
    FROM (SELECT tariff_id FROM tariffs
          WHERE valid_from <= CAST(:NEW.start_time AS DATE)
          ORDER BY valid_from DESC, tariff_id)
    WHERE ROWNUM = 1;
    :NEW.tariff_id := v_tariff_id;
  END IF;

  SELECT price_per_kwh INTO v_price FROM tariffs WHERE tariff_id = v_tariff_id;
  :NEW.cost := ROUND(:NEW.energy_kwh * v_price, 2);
END;
/

-- FUNCTION: cost for given energy and tariff
CREATE OR REPLACE FUNCTION fn_calc_cost (
  p_energy_kwh IN NUMBER,
  p_tariff_id  IN NUMBER
) RETURN NUMBER
IS
  v_price tariffs.price_per_kwh%TYPE;
BEGIN
  SELECT price_per_kwh INTO v_price
  FROM tariffs
  WHERE tariff_id = p_tariff_id;

  RETURN ROUND(p_energy_kwh * v_price, 2);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END;
/

-- PROCEDURE: create a user by role name
CREATE OR REPLACE PROCEDURE sp_create_user (
  p_role_name     IN VARCHAR2,
  p_username      IN VARCHAR2,
  p_password_hash IN VARCHAR2,
  p_name          IN VARCHAR2,
  p_email         IN VARCHAR2,
  p_user_type     IN VARCHAR2 DEFAULT NULL,
  p_garage_id     IN NUMBER DEFAULT NULL
)
IS
  v_role_id roles.role_id%TYPE;
BEGIN
  SELECT role_id INTO v_role_id
  FROM roles
  WHERE role_name = p_role_name;

  INSERT INTO users (role_id, garage_id, username, password_hash, name, email, user_type)
  VALUES (v_role_id, p_garage_id, p_username, p_password_hash, p_name, p_email, p_user_type);

  COMMIT;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20001, 'Role not found: ' || p_role_name);
END;
/

-- PROCEDURE: create a charging session
CREATE OR REPLACE PROCEDURE sp_create_session (
  p_username     IN VARCHAR2,
  p_charger_id   IN NUMBER,
  p_plate_number IN VARCHAR2,
  p_start_time   IN TIMESTAMP,
  p_end_time     IN TIMESTAMP,
  p_energy_kwh   IN NUMBER
)
IS
  v_user_id    users.user_id%TYPE;
  v_vehicle_id vehicles.vehicle_id%TYPE;
  v_status     chargers.status%TYPE;
BEGIN
  SELECT user_id INTO v_user_id FROM users WHERE username = p_username;
  SELECT status INTO v_status FROM chargers WHERE charger_id = p_charger_id;

  IF v_status IN ('maintenance', 'offline') THEN
    RAISE_APPLICATION_ERROR(-20002, 'Charger is not available: ' || v_status);
  END IF;

  SELECT vehicle_id INTO v_vehicle_id
  FROM vehicles
  WHERE plate_number = p_plate_number AND user_id = v_user_id;

  INSERT INTO sessions (user_id, charger_id, vehicle_id, start_time, end_time, energy_kwh)
  VALUES (v_user_id, p_charger_id, v_vehicle_id, p_start_time, p_end_time, p_energy_kwh);

  COMMIT;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20003, 'User, charger or vehicle not found');
END;
/

-- TRIGGER: refuse new sessions on chargers in maintenance/offline
CREATE OR REPLACE TRIGGER trg_sessions_bi_check_charger
BEFORE INSERT ON sessions
FOR EACH ROW
DECLARE
  v_status chargers.status%TYPE;
BEGIN
  SELECT status INTO v_status
  FROM chargers
  WHERE charger_id = :NEW.charger_id;

  IF v_status IN ('maintenance', 'offline') THEN
    RAISE_APPLICATION_ERROR(-20010, 'Charger is not available for new sessions');
  END IF;
END;
/

-- TRIGGER: create a pending payment for every new session
CREATE OR REPLACE TRIGGER trg_sessions_ai_payment
AFTER INSERT ON sessions
FOR EACH ROW
BEGIN
  INSERT INTO payments (session_id, amount, method, status, paid_at)
  VALUES (:NEW.session_id, :NEW.cost, NULL, 'pending', NULL);
END;
/

-- TRIGGER: keep the pending payment amount in sync with the session cost
CREATE OR REPLACE TRIGGER trg_sessions_au_payment
AFTER UPDATE ON sessions
FOR EACH ROW
BEGIN
  IF :NEW.cost <> :OLD.cost THEN
    UPDATE payments
    SET amount = :NEW.cost
    WHERE session_id = :NEW.session_id
      AND status = 'pending';
  END IF;
END;
/

-- TRIGGER (compound): charger status follows maintenance records.
-- A charger becomes available only when its LAST open issue is resolved.
CREATE OR REPLACE TRIGGER trg_maintenance_status
FOR INSERT OR UPDATE OF resolved_on ON maintenance
COMPOUND TRIGGER

  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  v_to_maintenance t_ids;
  v_to_check       t_ids;

  AFTER EACH ROW IS
  BEGIN
    IF INSERTING AND :NEW.resolved_on IS NULL THEN
      v_to_maintenance(v_to_maintenance.COUNT + 1) := :NEW.charger_id;
    ELSIF UPDATING AND :NEW.resolved_on IS NOT NULL AND :OLD.resolved_on IS NULL THEN
      v_to_check(v_to_check.COUNT + 1) := :NEW.charger_id;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_open NUMBER;
  BEGIN
    FOR i IN 1 .. v_to_maintenance.COUNT LOOP
      UPDATE chargers SET status = 'maintenance'
      WHERE charger_id = v_to_maintenance(i);
    END LOOP;

    FOR i IN 1 .. v_to_check.COUNT LOOP
      SELECT COUNT(*) INTO v_open
      FROM maintenance
      WHERE charger_id = v_to_check(i) AND resolved_on IS NULL;

      IF v_open = 0 THEN
        UPDATE chargers SET status = 'available'
        WHERE charger_id = v_to_check(i);
      END IF;
    END LOOP;
  END AFTER STATEMENT;

END trg_maintenance_status;
/

-- FUNCTION: total energy a user has charged
CREATE OR REPLACE FUNCTION fn_user_total_kwh (p_user_id IN NUMBER)
RETURN NUMBER
IS
  v_total NUMBER;
BEGIN
  SELECT NVL(SUM(energy_kwh), 0) INTO v_total
  FROM sessions
  WHERE user_id = p_user_id;

  RETURN v_total;
END;
/

-- FUNCTION: revenue of one garage in one year
CREATE OR REPLACE FUNCTION fn_garage_revenue (
  p_garage_id IN NUMBER,
  p_year      IN NUMBER
) RETURN NUMBER
IS
  v_rev NUMBER;
BEGIN
  SELECT NVL(SUM(s.cost), 0) INTO v_rev
  FROM sessions s
  JOIN chargers c ON c.charger_id = s.charger_id
  WHERE c.garage_id = p_garage_id
    AND EXTRACT(YEAR FROM s.start_time) = p_year;

  RETURN v_rev;
END;
/

-- PROCEDURE: pay a session (pending payment becomes paid)
CREATE OR REPLACE PROCEDURE sp_pay_session (
  p_session_id IN NUMBER,
  p_method     IN VARCHAR2
)
IS
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM payments
  WHERE session_id = p_session_id;

  IF v_count = 0 THEN
    RAISE_APPLICATION_ERROR(-20020, 'No payment found for this session');
  END IF;

  UPDATE payments
  SET method  = p_method,
      status  = 'paid',
      paid_at = SYSTIMESTAMP
  WHERE session_id = p_session_id;

  COMMIT;
END;
/

-- PROCEDURE: monthly revenue report per garage (returns a cursor)
CREATE OR REPLACE PROCEDURE sp_monthly_revenue (
  p_year   IN  NUMBER,
  p_month  IN  NUMBER,
  p_result OUT SYS_REFCURSOR
)
IS
BEGIN
  OPEN p_result FOR
    SELECT g.name AS garage,
           COUNT(s.session_id)         AS sessions,
           ROUND(SUM(s.energy_kwh), 2) AS kwh,
           ROUND(SUM(s.cost), 2)       AS revenue
    FROM sessions s
    JOIN chargers c ON c.charger_id = s.charger_id
    JOIN garages  g ON g.garage_id  = c.garage_id
    WHERE EXTRACT(YEAR FROM s.start_time)  = p_year
      AND EXTRACT(MONTH FROM s.start_time) = p_month
    GROUP BY g.garage_id, g.name
    ORDER BY revenue DESC;
END;
/

-- PROCEDURE: close a maintenance record (trigger frees the charger)
CREATE OR REPLACE PROCEDURE sp_close_maintenance (
  p_maintenance_id IN NUMBER,
  p_cost           IN NUMBER
)
IS
BEGIN
  UPDATE maintenance
  SET resolved_on = TRUNC(SYSDATE),
      cost        = p_cost
  WHERE maintenance_id = p_maintenance_id
    AND resolved_on IS NULL;

  IF SQL%ROWCOUNT = 0 THEN
    RAISE_APPLICATION_ERROR(-20030, 'Maintenance record not found or already closed');
  END IF;

  COMMIT;
END;
/
