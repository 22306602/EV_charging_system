-- EV Charging Management System - PL/SQL blocks (5)

-- 1) TRIGGER: calculates duration, picks tariff, calculates cost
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

-- 2) FUNCTION: cost for given energy and tariff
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

-- 3) PROCEDURE: create a user by role name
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

-- 4) TRIGGER: charger status follows maintenance records
CREATE OR REPLACE TRIGGER trg_maintenance_status
AFTER INSERT OR UPDATE OF resolved_on ON maintenance
FOR EACH ROW
BEGIN
  IF :NEW.resolved_on IS NULL THEN
    UPDATE chargers SET status = 'maintenance'
    WHERE charger_id = :NEW.charger_id;
  ELSE
    UPDATE chargers SET status = 'available'
    WHERE charger_id = :NEW.charger_id;
  END IF;
END;
/

-- 5) PROCEDURE: create a charging session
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
