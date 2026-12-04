#!/usr/bin/env python3
"""
oracle_lab.py - Laboratorio SQL ligero (sintaxis Oracle sobre SQLite) y validador
estatico de scripts .sql. Pensado para practicar o revisar SQL sin necesidad de
instalar Docker ni Oracle Database.

Solo usa la biblioteca estandar de Python 3 (sin dependencias externas).
Licencia: MIT
"""

import argparse
import calendar
import datetime
import json
import math
import os
import re
import sqlite3
import sys
import time
from pathlib import Path

VERSION = "3.0.0"

# ---------------------------------------------------------------------------
#  Colores y formato de salida
# ---------------------------------------------------------------------------
USE_COLOR = sys.stdout.isatty() and not os.environ.get("NO_COLOR")


def col(code: str, text: str) -> str:
    if not USE_COLOR:
        return text
    return f"\033[{code}m{text}\033[0m"


def c_bold(t: str) -> str: return col("1", t)
def c_dim(t: str) -> str: return col("2", t)
def c_red(t: str) -> str: return col("31", t)
def c_green(t: str) -> str: return col("32", t)
def c_yellow(t: str) -> str: return col("33", t)
def c_cyan(t: str) -> str: return col("36", t)


# ---------------------------------------------------------------------------
#  Funciones compatibles con Oracle registradas en SQLite
# ---------------------------------------------------------------------------
def _parse_date(val) -> datetime.datetime:
    if val is None:
        return None
    if isinstance(val, datetime.datetime):
        return val
    s = str(val).strip()
    for fmt in (
        "%Y-%m-%d %H:%M:%S",
        "%Y-%m-%d",
        "%d/%m/%Y %H:%M:%S",
        "%d/%m/%Y",
        "%d-%m-%Y",
        "%Y/%m/%d",
    ):
        try:
            return datetime.datetime.strptime(s, fmt)
        except ValueError:
            pass
    raise ValueError(f"Formato de fecha no reconocido: {s}")


def _ora_fmt_to_py(fmt: str) -> str:
    # Sustituimos tokens largos antes que los cortos para evitar colisiones
    tokens = [
        ("YYYY", "%Y"),
        ("RRRR", "%Y"),
        ("YY", "%y"),
        ("RR", "%y"),
        ("MONTH", "%B"),
        ("MON", "%b"),
        ("MM", "%m"),
        ("DAY", "%A"),
        ("DY", "%a"),
        ("DD", "%d"),
        ("HH24", "%H"),
        ("HH12", "%I"),
        ("HH", "%I"),
        ("MI", "%M"),
        ("SS", "%S"),
    ]
    out = fmt.upper()
    for ora_tok, py_tok in tokens:
        out = out.replace(ora_tok, py_tok)
    return out


def fn_nvl(a, b):
    return b if a is None else a


def fn_nvl2(a, b, c):
    return b if a is not None else c


def fn_decode(*args):
    if len(args) < 3:
        return None
    expr = args[0]
    i = 1
    while i + 1 < len(args):
        search, result = args[i], args[i + 1]
        if (expr is None and search is None) or (expr == search):
            return result
        i += 2
    return args[-1] if len(args) % 2 == 0 else None


def fn_sysdate():
    return datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def fn_systimestamp():
    return datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S.%f")


def fn_user():
    return "ALUMNO"


def fn_to_char(val, fmt=None):
    if val is None:
        return None
    if fmt is None:
        return str(val)
    fmt_u = str(fmt).upper().strip()
    # Si la mascara contiene tokens de fecha
    if any(k in fmt_u for k in ("YY", "RR", "MM", "DD", "HH", "MI", "SS", "MON", "DAY")):
        dt = _parse_date(val)
        return dt.strftime(_ora_fmt_to_py(fmt_u))
    # Formato numerico sencillo (p.ej. 999,999.00 o 9999D99)
    try:
        num = float(val)
        if "." in fmt_u:
            dec = len(fmt_u.split(".", 1)[1].rstrip(" "))
            if "," in fmt_u:
                return f"{num:,.{dec}f}"
            return f"{num:.{dec}f}"
        if "," in fmt_u:
            return f"{num:,.0f}"
        return f"{num:.0f}"
    except (TypeError, ValueError):
        return str(val)


def fn_to_date(val, fmt="YYYY-MM-DD"):
    if val is None:
        return None
    py_fmt = _ora_fmt_to_py(str(fmt))
    dt = datetime.datetime.strptime(str(val).strip(), py_fmt)
    if any(k in str(fmt).upper() for k in ("HH", "MI", "SS")):
        return dt.strftime("%Y-%m-%d %H:%M:%S")
    return dt.strftime("%Y-%m-%d")


def fn_to_number(val):
    if val is None:
        return None
    s = str(val).strip().replace(",", ".")
    try:
        f = float(s)
        return int(f) if f.is_integer() else f
    except ValueError:
        raise ValueError(f"ORA-01722: numero no valido ({val})")


def fn_trunc(val, n=None):
    if val is None:
        return None
    # Caso fecha
    if isinstance(val, str) and ("-" in val or "/" in val):
        dt = _parse_date(val)
        unit = (str(n).upper() if n else "DD")
        if unit in ("Y", "YY", "YYY", "YYYY", "YEAR"):
            return dt.strftime("%Y-01-01")
        if unit in ("MM", "MON", "MONTH"):
            return dt.strftime("%Y-%m-01")
        return dt.strftime("%Y-%m-%d")
    # Caso numero
    num = float(val)
    places = int(n) if n is not None else 0
    factor = 10 ** places
    res = math.trunc(num * factor) / factor
    return int(res) if places <= 0 and res.is_integer() else res


def fn_initcap(s):
    if s is None:
        return None
    return re.sub(r"[A-Za-zÀ-ÿ0-9]+", lambda m: m.group(0)[0].upper() + m.group(0)[1:].lower(), str(s))


def fn_lpad(s, length, pad=" "):
    if s is None or length is None:
        return None
    s = str(s)
    n = int(length)
    if n <= 0:
        return ""
    if len(s) >= n:
        return s[:n]
    p = str(pad) if pad else " "
    need = n - len(s)
    return ((p * (need // len(p) + 1))[:need]) + s


def fn_rpad(s, length, pad=" "):
    if s is None or length is None:
        return None
    s = str(s)
    n = int(length)
    if n <= 0:
        return ""
    if len(s) >= n:
        return s[:n]
    p = str(pad) if pad else " "
    need = n - len(s)
    return s + ((p * (need // len(p) + 1))[:need])


def fn_concat(a, b):
    return ("" if a is None else str(a)) + ("" if b is None else str(b))


def fn_substr(s, pos, length=None):
    if s is None or pos is None:
        return None
    s = str(s)
    p = int(pos)
    if p == 0:
        p = 1
    idx = (p - 1) if p > 0 else (len(s) + p)
    if idx < 0 or idx >= len(s):
        return ""
    if length is None:
        return s[idx:]
    n = int(length)
    return "" if n <= 0 else s[idx:idx + n]


def fn_instr(s, sub, start=1, occ=1):
    if s is None or sub is None:
        return None
    s, sub = str(s), str(sub)
    st = int(start)
    oc = int(occ)
    if oc < 1:
        return 0
    if st >= 0:
        pos = max(0, st - 1)
        for _ in range(oc):
            idx = s.find(sub, pos)
            if idx == -1:
                return 0
            pos = idx + 1
        return pos
    else:
        end = len(s) + st + 1
        for _ in range(oc):
            idx = s.rfind(sub, 0, max(0, end))
            if idx == -1:
                return 0
            end = idx
        return idx + 1


def fn_months_between(d1, d2):
    if d1 is None or d2 is None:
        return None
    dt1, dt2 = _parse_date(d1), _parse_date(d2)
    months = (dt1.year - dt2.year) * 12 + (dt1.month - dt2.month)
    days_diff = (dt1.day - dt2.day) / 31.0
    return round(months + days_diff, 4)


def fn_add_months(d, n):
    if d is None or n is None:
        return None
    dt = _parse_date(d)
    total = dt.year * 12 + (dt.month - 1) + int(n)
    year, month = divmod(total, 12)
    month += 1
    day = min(dt.day, calendar.monthrange(year, month)[1])
    return dt.replace(year=year, month=month, day=day).strftime("%Y-%m-%d")


def fn_last_day(d):
    if d is None:
        return None
    dt = _parse_date(d)
    last = calendar.monthrange(dt.year, dt.month)[1]
    return dt.replace(day=last).strftime("%Y-%m-%d")


def fn_mod(a, b):
    if a is None or b is None:
        return None
    b = float(b)
    if b == 0:
        return a
    res = math.fmod(float(a), b)
    return int(res) if res.is_integer() else res


def fn_power(a, b):
    return None if (a is None or b is None) else math.pow(float(a), float(b))


def fn_sqrt(a):
    return None if a is None else math.sqrt(float(a))


def fn_ceil(a):
    return None if a is None else math.ceil(float(a))


def fn_floor(a):
    return None if a is None else math.floor(float(a))


def fn_sign(a):
    if a is None:
        return None
    v = float(a)
    return 1 if v > 0 else (-1 if v < 0 else 0)


def fn_greatest(*args):
    if any(x is None for x in args) or not args:
        return None
    return max(args)


def fn_least(*args):
    if any(x is None for x in args) or not args:
        return None
    return min(args)


def fn_regexp_like(text, pattern, flags=""):
    if text is None or pattern is None:
        return 0
    fl = 0
    if flags and "i" in str(flags).lower():
        fl |= re.IGNORECASE
    if flags and "m" in str(flags).lower():
        fl |= re.MULTILINE
    return 1 if re.search(str(pattern), str(text), fl) else 0


def register_oracle_functions(conn: sqlite3.Connection) -> None:
    conn.create_function("NVL", 2, fn_nvl)
    conn.create_function("NVL2", 3, fn_nvl2)
    conn.create_function("DECODE", -1, fn_decode)
    conn.create_function("SYSDATE", 0, fn_sysdate)
    conn.create_function("SYSTIMESTAMP", 0, fn_systimestamp)
    conn.create_function("USER", 0, fn_user)
    conn.create_function("TO_CHAR", 1, lambda v: fn_to_char(v, None))
    conn.create_function("TO_CHAR", 2, fn_to_char)
    conn.create_function("TO_DATE", 1, lambda v: fn_to_date(v, "YYYY-MM-DD"))
    conn.create_function("TO_DATE", 2, fn_to_date)
    conn.create_function("TO_NUMBER", 1, fn_to_number)
    conn.create_function("TRUNC", 1, lambda v: fn_trunc(v, None))
    conn.create_function("TRUNC", 2, fn_trunc)
    conn.create_function("INITCAP", 1, fn_initcap)
    conn.create_function("LPAD", 2, lambda s, n: fn_lpad(s, n, " "))
    conn.create_function("LPAD", 3, fn_lpad)
    conn.create_function("RPAD", 2, lambda s, n: fn_rpad(s, n, " "))
    conn.create_function("RPAD", 3, fn_rpad)
    conn.create_function("CONCAT", 2, fn_concat)
    conn.create_function("SUBSTR", 2, lambda s, p: fn_substr(s, p, None))
    conn.create_function("SUBSTR", 3, fn_substr)
    conn.create_function("INSTR", 2, lambda s, sub: fn_instr(s, sub, 1, 1))
    conn.create_function("INSTR", 3, lambda s, sub, st: fn_instr(s, sub, st, 1))
    conn.create_function("INSTR", 4, fn_instr)
    conn.create_function("MONTHS_BETWEEN", 2, fn_months_between)
    conn.create_function("ADD_MONTHS", 2, fn_add_months)
    conn.create_function("LAST_DAY", 1, fn_last_day)
    conn.create_function("MOD", 2, fn_mod)
    conn.create_function("POWER", 2, fn_power)
    conn.create_function("SQRT", 1, fn_sqrt)
    conn.create_function("CEIL", 1, fn_ceil)
    conn.create_function("FLOOR", 1, fn_floor)
    conn.create_function("SIGN", 1, fn_sign)
    conn.create_function("GREATEST", -1, fn_greatest)
    conn.create_function("LEAST", -1, fn_least)
    conn.create_function("REGEXP_LIKE", 2, lambda t, p: fn_regexp_like(t, p, ""))
    conn.create_function("REGEXP_LIKE", 3, fn_regexp_like)


# ---------------------------------------------------------------------------
#  Traductor ligero de sintaxis Oracle -> SQLite (respetando literales)
# ---------------------------------------------------------------------------
def _transform_outside_strings(sql: str, fn) -> str:
    """Aplica fn solo a los fragmentos fuera de comillas simples."""
    parts = []
    buf = []
    i = 0
    n = len(sql)
    while i < n:
        ch = sql[i]
        if ch == "'":
            if buf:
                parts.append(fn("".join(buf)))
                buf = []
            j = i + 1
            while j < n:
                if sql[j] == "'":
                    if j + 1 < n and sql[j + 1] == "'":
                        j += 2
                        continue
                    j += 1
                    break
                j += 1
            parts.append(sql[i:j])
            i = j
        else:
            buf.append(ch)
            i += 1
    if buf:
        parts.append(fn("".join(buf)))
    return "".join(parts)


def translate_oracle_sql(sql: str) -> str:
    def _xform(chunk: str) -> str:
        # SYSDATE / SYSTIMESTAMP sin parentesis
        chunk = re.sub(r"\bSYSDATE\b(?!\s*\()", "SYSDATE()", chunk, flags=re.IGNORECASE)
        chunk = re.sub(r"\bSYSTIMESTAMP\b(?!\s*\()", "SYSTIMESTAMP()", chunk, flags=re.IGNORECASE)
        # Operador de conjuntos MINUS -> EXCEPT
        chunk = re.sub(r"\bMINUS\b", "EXCEPT", chunk, flags=re.IGNORECASE)
        # FETCH FIRST N ROWS ONLY -> LIMIT N
        chunk = re.sub(
            r"\bFETCH\s+(?:FIRST|NEXT)\s+(\d+)\s+ROWS?\s+ONLY\b",
            r"LIMIT \1",
            chunk,
            flags=re.IGNORECASE,
        )
        # Tipos de datos Oracle en DDL
        chunk = re.sub(r"\bN?VARCHAR2\s*\(\s*\d+(?:\s+(?:BYTE|CHAR))?\s*\)", "TEXT", chunk, flags=re.IGNORECASE)
        chunk = re.sub(r"\bNUMBER\s*\(\s*\d+\s*(?:,\s*\d+\s*)?\)", "NUMERIC", chunk, flags=re.IGNORECASE)
        chunk = re.sub(r"\bNUMBER\b", "NUMERIC", chunk, flags=re.IGNORECASE)
        chunk = re.sub(r"\bCLOB\b", "TEXT", chunk, flags=re.IGNORECASE)
        chunk = re.sub(r"\bTIMESTAMP(?:\(\d+\))?\b", "TEXT", chunk, flags=re.IGNORECASE)
        # CREATE OR REPLACE VIEW -> DROP + CREATE se maneja antes; aqui quitamos OR REPLACE
        chunk = re.sub(r"\bCREATE\s+OR\s+REPLACE\s+VIEW\b", "CREATE VIEW", chunk, flags=re.IGNORECASE)
        return chunk

    out = _transform_outside_strings(sql, _xform)
    # ROWNUM <= N o ROWNUM < N sencillos al final de WHERE
    m = re.search(r"\bWHERE\s+ROWNUM\s*<=\s*(\d+)\s*$", out, flags=re.IGNORECASE)
    if m:
        out = out[:m.start()] + f"LIMIT {m.group(1)}"
    else:
        m = re.search(r"\bAND\s+ROWNUM\s*<=\s*(\d+)\s*$", out, flags=re.IGNORECASE)
        if m:
            out = out[:m.start()] + f"LIMIT {m.group(1)}"
    return out


# ---------------------------------------------------------------------------
#  Esquemas de practica (SCOTT, HR y TIENDA) + vistas de diccionario
# ---------------------------------------------------------------------------
SCHEMA_BASE = """
CREATE TABLE IF NOT EXISTS DUAL (DUMMY TEXT);
DELETE FROM DUAL;
INSERT INTO DUAL VALUES ('X');

DROP VIEW IF EXISTS USER_TABLES;
CREATE VIEW USER_TABLES AS
  SELECT UPPER(name) AS TABLE_NAME, 'USERS' AS TABLESPACE_NAME, 'VALID' AS STATUS
  FROM sqlite_master
  WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND UPPER(name) <> 'DUAL';

DROP VIEW IF EXISTS USER_VIEWS;
CREATE VIEW USER_VIEWS AS
  SELECT UPPER(name) AS VIEW_NAME, sql AS TEXT
  FROM sqlite_master
  WHERE type = 'view' AND UPPER(name) NOT IN ('USER_TABLES', 'USER_VIEWS');
"""

SCHEMA_SCOTT = """
DROP TABLE IF EXISTS EMP;
DROP TABLE IF EXISTS DEPT;
DROP TABLE IF EXISTS SALGRADE;

CREATE TABLE DEPT (
  DEPTNO INTEGER PRIMARY KEY,
  DNAME  TEXT NOT NULL,
  LOC    TEXT
);

CREATE TABLE EMP (
  EMPNO    INTEGER PRIMARY KEY,
  ENAME    TEXT NOT NULL,
  JOB      TEXT,
  MGR      INTEGER,
  HIREDATE TEXT,
  SAL      REAL,
  COMM     REAL,
  DEPTNO   INTEGER REFERENCES DEPT(DEPTNO)
);

CREATE TABLE SALGRADE (
  GRADE INTEGER PRIMARY KEY,
  LOSAL REAL,
  HISAL REAL
);

INSERT INTO DEPT VALUES (10, 'ACCOUNTING', 'NEW YORK');
INSERT INTO DEPT VALUES (20, 'RESEARCH',   'DALLAS');
INSERT INTO DEPT VALUES (30, 'SALES',      'CHICAGO');
INSERT INTO DEPT VALUES (40, 'OPERATIONS', 'BOSTON');

INSERT INTO EMP VALUES (7839, 'KING',   'PRESIDENT', NULL, '1981-11-17', 5000, NULL, 10);
INSERT INTO EMP VALUES (7698, 'BLAKE',  'MANAGER',   7839, '1981-05-01', 2850, NULL, 30);
INSERT INTO EMP VALUES (7782, 'CLARK',  'MANAGER',   7839, '1981-06-09', 2450, NULL, 10);
INSERT INTO EMP VALUES (7566, 'JONES',  'MANAGER',   7839, '1981-04-02', 2975, NULL, 20);
INSERT INTO EMP VALUES (7788, 'SCOTT',  'ANALYST',   7566, '1987-04-19', 3000, NULL, 20);
INSERT INTO EMP VALUES (7902, 'FORD',   'ANALYST',   7566, '1981-12-03', 3000, NULL, 20);
INSERT INTO EMP VALUES (7369, 'SMITH',  'CLERK',     7902, '1980-12-17',  800, NULL, 20);
INSERT INTO EMP VALUES (7499, 'ALLEN',  'SALESMAN',  7698, '1981-02-20', 1600,  300, 30);
INSERT INTO EMP VALUES (7521, 'WARD',   'SALESMAN',  7698, '1981-02-22', 1250,  500, 30);
INSERT INTO EMP VALUES (7654, 'MARTIN', 'SALESMAN',  7698, '1981-09-28', 1250, 1400, 30);
INSERT INTO EMP VALUES (7844, 'TURNER', 'SALESMAN',  7698, '1981-09-08', 1500,    0, 30);
INSERT INTO EMP VALUES (7876, 'ADAMS',  'CLERK',     7788, '1987-05-23', 1100, NULL, 20);
INSERT INTO EMP VALUES (7900, 'JAMES',  'CLERK',     7698, '1981-12-03',  950, NULL, 30);
INSERT INTO EMP VALUES (7934, 'MILLER', 'CLERK',     7782, '1982-01-23', 1300, NULL, 10);

INSERT INTO SALGRADE VALUES (1,  700, 1200);
INSERT INTO SALGRADE VALUES (2, 1201, 1400);
INSERT INTO SALGRADE VALUES (3, 1401, 2000);
INSERT INTO SALGRADE VALUES (4, 2001, 3000);
INSERT INTO SALGRADE VALUES (5, 3001, 9999);
"""

SCHEMA_HR = """
DROP TABLE IF EXISTS EMPLOYEES;
DROP TABLE IF EXISTS DEPARTMENTS;
DROP TABLE IF EXISTS JOBS;
DROP TABLE IF EXISTS LOCATIONS;

CREATE TABLE LOCATIONS (
  LOCATION_ID    INTEGER PRIMARY KEY,
  CITY           TEXT NOT NULL,
  COUNTRY_ID     TEXT NOT NULL
);

CREATE TABLE JOBS (
  JOB_ID     TEXT PRIMARY KEY,
  JOB_TITLE  TEXT NOT NULL,
  MIN_SALARY REAL,
  MAX_SALARY REAL
);

CREATE TABLE DEPARTMENTS (
  DEPARTMENT_ID   INTEGER PRIMARY KEY,
  DEPARTMENT_NAME TEXT NOT NULL,
  MANAGER_ID      INTEGER,
  LOCATION_ID     INTEGER REFERENCES LOCATIONS(LOCATION_ID)
);

CREATE TABLE EMPLOYEES (
  EMPLOYEE_ID    INTEGER PRIMARY KEY,
  FIRST_NAME     TEXT,
  LAST_NAME      TEXT NOT NULL,
  EMAIL          TEXT NOT NULL UNIQUE,
  HIRE_DATE      TEXT NOT NULL,
  JOB_ID         TEXT NOT NULL REFERENCES JOBS(JOB_ID),
  SALARY         REAL,
  COMMISSION_PCT REAL,
  MANAGER_ID     INTEGER,
  DEPARTMENT_ID  INTEGER REFERENCES DEPARTMENTS(DEPARTMENT_ID)
);

INSERT INTO LOCATIONS VALUES (1400, 'Southlake', 'US');
INSERT INTO LOCATIONS VALUES (1500, 'South San Francisco', 'US');
INSERT INTO LOCATIONS VALUES (1700, 'Seattle', 'US');
INSERT INTO LOCATIONS VALUES (2500, 'Oxford', 'UK');
INSERT INTO LOCATIONS VALUES (2800, 'Madrid', 'ES');

INSERT INTO JOBS VALUES ('AD_PRES', 'President', 20000, 40000);
INSERT INTO JOBS VALUES ('AD_VP',   'Vice President', 15000, 30000);
INSERT INTO JOBS VALUES ('IT_PROG', 'Programmer', 4000, 10000);
INSERT INTO JOBS VALUES ('SA_MAN',  'Sales Manager', 10000, 20000);
INSERT INTO JOBS VALUES ('SA_REP',  'Sales Representative', 6000, 12000);
INSERT INTO JOBS VALUES ('FI_MGR',  'Finance Manager', 8200, 16000);
INSERT INTO JOBS VALUES ('FI_ACC',  'Accountant', 4200, 9000);

INSERT INTO DEPARTMENTS VALUES (10, 'Administration', 100, 1700);
INSERT INTO DEPARTMENTS VALUES (60, 'IT',             103, 1400);
INSERT INTO DEPARTMENTS VALUES (80, 'Sales',          145, 2500);
INSERT INTO DEPARTMENTS VALUES (90, 'Executive',      100, 1700);
INSERT INTO DEPARTMENTS VALUES (100,'Finance',        108, 2800);

INSERT INTO EMPLOYEES VALUES (100, 'Steven',    'King',      'SKING',    '2018-06-17', 'AD_PRES', 24000, NULL, NULL, 90);
INSERT INTO EMPLOYEES VALUES (101, 'Neena',     'Kochhar',   'NKOCHHAR', '2019-09-21', 'AD_VP',   17000, NULL,  100, 90);
INSERT INTO EMPLOYEES VALUES (102, 'Lex',       'De Haan',   'LDEHAAN',  '2019-01-13', 'AD_VP',   17000, NULL,  100, 90);
INSERT INTO EMPLOYEES VALUES (103, 'Alexander', 'Hunold',    'AHUNOLD',  '2020-01-03', 'IT_PROG',  9000, NULL,  102, 60);
INSERT INTO EMPLOYEES VALUES (104, 'Bruce',     'Ernst',     'BERNST',   '2021-05-21', 'IT_PROG',  6000, NULL,  103, 60);
INSERT INTO EMPLOYEES VALUES (105, 'David',     'Austin',    'DAUSTIN',  '2022-06-25', 'IT_PROG',  4800, NULL,  103, 60);
INSERT INTO EMPLOYEES VALUES (108, 'Nancy',     'Greenberg', 'NGREENBE', '2020-08-17', 'FI_MGR',  12000, NULL,  101, 100);
INSERT INTO EMPLOYEES VALUES (109, 'Daniel',    'Faviet',    'DFAVIET',  '2021-08-16', 'FI_ACC',   9000, NULL,  108, 100);
INSERT INTO EMPLOYEES VALUES (145, 'John',      'Russell',   'JRUSSEL',  '2020-10-01', 'SA_MAN',  14000, 0.40,  100, 80);
INSERT INTO EMPLOYEES VALUES (146, 'Karen',     'Partners',  'KPARTNER', '2021-01-05', 'SA_MAN',  13500, 0.30,  100, 80);
INSERT INTO EMPLOYEES VALUES (150, 'Peter',     'Tucker',    'PTUCKER',  '2022-01-30', 'SA_REP',  10000, 0.30,  145, 80);
INSERT INTO EMPLOYEES VALUES (151, 'David',     'Bernstein', 'DBERNSTE', '2022-03-24', 'SA_REP',   9500, 0.25,  145, 80);
INSERT INTO EMPLOYEES VALUES (178, 'Kimberely', 'Grant',     'KGRANT',   '2023-05-24', 'SA_REP',   7000, 0.15,  146, NULL);
"""

SCHEMA_TIENDA = """
DROP TABLE IF EXISTS LINEAS_PEDIDO;
DROP TABLE IF EXISTS PEDIDOS;
DROP TABLE IF EXISTS PRODUCTOS;
DROP TABLE IF EXISTS CLIENTES;

CREATE TABLE CLIENTES (
  ID_CLIENTE INTEGER PRIMARY KEY,
  NOMBRE     TEXT NOT NULL,
  CIUDAD     TEXT NOT NULL,
  EMAIL      TEXT UNIQUE,
  ALTA       TEXT NOT NULL
);

CREATE TABLE PRODUCTOS (
  ID_PRODUCTO INTEGER PRIMARY KEY,
  NOMBRE      TEXT NOT NULL,
  CATEGORIA   TEXT NOT NULL,
  PRECIO      REAL NOT NULL CHECK (PRECIO >= 0),
  STOCK       INTEGER NOT NULL CHECK (STOCK >= 0)
);

CREATE TABLE PEDIDOS (
  ID_PEDIDO   INTEGER PRIMARY KEY,
  ID_CLIENTE  INTEGER NOT NULL REFERENCES CLIENTES(ID_CLIENTE),
  FECHA       TEXT NOT NULL,
  ESTADO      TEXT NOT NULL CHECK (ESTADO IN ('PENDIENTE','PAGADO','ENVIADO','CANCELADO'))
);

CREATE TABLE LINEAS_PEDIDO (
  ID_PEDIDO   INTEGER NOT NULL REFERENCES PEDIDOS(ID_PEDIDO),
  ID_PRODUCTO INTEGER NOT NULL REFERENCES PRODUCTOS(ID_PRODUCTO),
  CANTIDAD    INTEGER NOT NULL CHECK (CANTIDAD > 0),
  PRECIO_UNIT REAL NOT NULL,
  PRIMARY KEY (ID_PEDIDO, ID_PRODUCTO)
);

INSERT INTO CLIENTES VALUES (1, 'Laura Gomez',   'Madrid',   'laura@ejemplo.es',  '2024-01-12');
INSERT INTO CLIENTES VALUES (2, 'Carlos Ruiz',   'Sevilla',  'carlos@ejemplo.es', '2024-03-04');
INSERT INTO CLIENTES VALUES (3, 'Marta Perez',   'Valencia', 'marta@ejemplo.es',  '2024-05-19');
INSERT INTO CLIENTES VALUES (4, 'Javier Lopez',  'Madrid',   'javier@ejemplo.es', '2025-02-01');
INSERT INTO CLIENTES VALUES (5, 'Elena Navarro', 'Bilbao',   'elena@ejemplo.es',  '2025-06-15');

INSERT INTO PRODUCTOS VALUES (10, 'Teclado mecanico',  'Perifericos',  79.90, 25);
INSERT INTO PRODUCTOS VALUES (11, 'Raton ergonomico',  'Perifericos',  45.00, 40);
INSERT INTO PRODUCTOS VALUES (12, 'Monitor 27 IPS',    'Pantallas',   249.00, 12);
INSERT INTO PRODUCTOS VALUES (13, 'SSD NVMe 1TB',      'Almacenamiento', 89.50, 30);
INSERT INTO PRODUCTOS VALUES (14, 'Hub USB-C 7 en 1',  'Accesorios',   34.95, 50);
INSERT INTO PRODUCTOS VALUES (15, 'Webcam 1080p',      'Perifericos',  59.00,  0);

INSERT INTO PEDIDOS VALUES (1001, 1, '2025-09-10', 'ENVIADO');
INSERT INTO PEDIDOS VALUES (1002, 2, '2025-09-12', 'PAGADO');
INSERT INTO PEDIDOS VALUES (1003, 1, '2025-10-03', 'ENVIADO');
INSERT INTO PEDIDOS VALUES (1004, 3, '2025-10-15', 'CANCELADO');
INSERT INTO PEDIDOS VALUES (1005, 4, '2025-11-02', 'PENDIENTE');

INSERT INTO LINEAS_PEDIDO VALUES (1001, 10, 1,  79.90);
INSERT INTO LINEAS_PEDIDO VALUES (1001, 11, 2,  45.00);
INSERT INTO LINEAS_PEDIDO VALUES (1002, 12, 1, 249.00);
INSERT INTO LINEAS_PEDIDO VALUES (1003, 13, 2,  89.50);
INSERT INTO LINEAS_PEDIDO VALUES (1003, 14, 1,  34.95);
INSERT INTO LINEAS_PEDIDO VALUES (1004, 15, 1,  59.00);
INSERT INTO LINEAS_PEDIDO VALUES (1005, 12, 2, 249.00);
"""


# ---------------------------------------------------------------------------
#  20 ejercicios progresivos con autocorreccion
# ---------------------------------------------------------------------------
EXERCISES = [
    # Nivel 1: Basico (SCOTT)
    {
        "id": 1, "nivel": "Basico", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME y SAL de los empleados que ganan mas de 2000, ordenados por SAL descendente.",
        "pista": "Usa SELECT ename, sal FROM emp WHERE sal > 2000 ORDER BY sal DESC;",
        "solucion": "SELECT ename, sal FROM emp WHERE sal > 2000 ORDER BY sal DESC;",
    },
    {
        "id": 2, "nivel": "Basico", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME y JOB de los empleados cuyo nombre empieza por 'A' o por 'M', ordenados alfabeticamente por ENAME.",
        "pista": "Combina dos condiciones LIKE con OR (o REGEXP_LIKE) y ORDER BY ename.",
        "solucion": "SELECT ename, job FROM emp WHERE ename LIKE 'A%' OR ename LIKE 'M%' ORDER BY ename;",
    },
    {
        "id": 3, "nivel": "Basico", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME y COMM de los empleados que tienen comision no nula y mayor que 0, ordenados por ENAME.",
        "pista": "En Oracle nunca uses = NULL ni != NULL; usa COMM IS NOT NULL AND COMM > 0.",
        "solucion": "SELECT ename, comm FROM emp WHERE comm IS NOT NULL AND comm > 0 ORDER BY ename;",
    },
    {
        "id": 4, "nivel": "Basico", "esquema": "scott", "orden": True,
        "enunciado": "Lista los puestos (JOB) distintos que existen en EMP, ordenados alfabeticamente.",
        "pista": "Usa SELECT DISTINCT job FROM emp ORDER BY job;",
        "solucion": "SELECT DISTINCT job FROM emp ORDER BY job;",
    },
    {
        "id": 5, "nivel": "Basico", "esquema": "tienda", "orden": True,
        "enunciado": "Muestra NOMBRE y PRECIO de los productos de la categoria 'Perifericos' con stock mayor que 0, ordenados por precio ascendente.",
        "pista": "Filtra categoria = 'Perifericos' AND stock > 0.",
        "solucion": "SELECT nombre, precio FROM productos WHERE categoria = 'Perifericos' AND stock > 0 ORDER BY precio ASC;",
    },
    # Nivel 2: Funciones Oracle y agrupaciones
    {
        "id": 6, "nivel": "Funciones", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME y el ingreso total mensual (SAL + comision, tratando NULL como 0 usando NVL) para el departamento 30, ordenado por ENAME.",
        "pista": "Usa sal + NVL(comm, 0) filtrando WHERE deptno = 30.",
        "solucion": "SELECT ename, sal + NVL(comm, 0) AS total FROM emp WHERE deptno = 30 ORDER BY ename;",
    },
    {
        "id": 7, "nivel": "Funciones", "esquema": "scott", "orden": True,
        "enunciado": "Calcula por cada DEPTNO el numero de empleados y el salario medio redondeado a 2 decimales, ordenado por DEPTNO.",
        "pista": "Agrupa con GROUP BY deptno usando COUNT(*) y ROUND(AVG(sal), 2).",
        "solucion": "SELECT deptno, COUNT(*), ROUND(AVG(sal), 2) FROM emp GROUP BY deptno ORDER BY deptno;",
    },
    {
        "id": 8, "nivel": "Funciones", "esquema": "scott", "orden": True,
        "enunciado": "Muestra los puestos (JOB) y su salario maximo solo para aquellos puestos cuyo salario medio supere 2000, ordenados por JOB.",
        "pista": "Filtra grupos con HAVING AVG(sal) > 2000.",
        "solucion": "SELECT job, MAX(sal) FROM emp GROUP BY job HAVING AVG(sal) > 2000 ORDER BY job;",
    },
    {
        "id": 9, "nivel": "Funciones", "esquema": "scott", "orden": True,
        "enunciado": "Usando DECODE o CASE, muestra ENAME y una etiqueta: 'Alto' si SAL >= 3000, 'Medio' si SAL >= 1500, y 'Base' en otro caso. Ordena por ENAME.",
        "pista": "CASE WHEN sal >= 3000 THEN 'Alto' WHEN sal >= 1500 THEN 'Medio' ELSE 'Base' END",
        "solucion": "SELECT ename, CASE WHEN sal >= 3000 THEN 'Alto' WHEN sal >= 1500 THEN 'Medio' ELSE 'Base' END AS nivel FROM emp ORDER BY ename;",
    },
    {
        "id": 10, "nivel": "Funciones", "esquema": "scott", "orden": False,
        "enunciado": "Usando la tabla DUAL y TO_CHAR, devuelve la fecha '2026-05-15' formateada como '15/05/2026'.",
        "pista": "SELECT TO_CHAR(TO_DATE('2026-05-15','YYYY-MM-DD'), 'DD/MM/YYYY') FROM dual;",
        "solucion": "SELECT TO_CHAR(TO_DATE('2026-05-15', 'YYYY-MM-DD'), 'DD/MM/YYYY') FROM dual;",
    },
    # Nivel 3: JOINs
    {
        "id": 11, "nivel": "JOINs", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME, DNAME y LOC de todos los empleados del departamento ubicado en 'DALLAS', ordenados por ENAME.",
        "pista": "Une EMP y DEPT por deptno y filtra loc = 'DALLAS'.",
        "solucion": "SELECT e.ename, d.dname, d.loc FROM emp e JOIN dept d ON e.deptno = d.deptno WHERE d.loc = 'DALLAS' ORDER BY e.ename;",
    },
    {
        "id": 12, "nivel": "JOINs", "esquema": "scott", "orden": True,
        "enunciado": "Muestra todos los departamentos (DNAME) y cuantos empleados tiene cada uno (incluyendo los que tienen 0), ordenado por DNAME.",
        "pista": "Usa LEFT JOIN desde DEPT hacia EMP y COUNT(e.empno) (no COUNT(*)).",
        "solucion": "SELECT d.dname, COUNT(e.empno) FROM dept d LEFT JOIN emp e ON d.deptno = e.deptno GROUP BY d.dname ORDER BY d.dname;",
    },
    {
        "id": 13, "nivel": "JOINs", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME y el nombre de su jefe directo (solo empleados que tengan jefe), ordenados por ENAME.",
        "pista": "Haz un SELF JOIN de EMP consigo misma: e.mgr = j.empno.",
        "solucion": "SELECT e.ename, j.ename AS jefe FROM emp e JOIN emp j ON e.mgr = j.empno ORDER BY e.ename;",
    },
    {
        "id": 14, "nivel": "JOINs", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME, SAL y su grado salarial (GRADE de SALGRADE) para los empleados con grado 4 o 5, ordenados por SAL descendente y ENAME.",
        "pista": "Une EMP con SALGRADE usando e.sal BETWEEN s.losal AND s.hisal.",
        "solucion": "SELECT e.ename, e.sal, s.grade FROM emp e JOIN salgrade s ON e.sal BETWEEN s.losal AND s.hisal WHERE s.grade IN (4, 5) ORDER BY e.sal DESC, e.ename;",
    },
    {
        "id": 15, "nivel": "JOINs", "esquema": "tienda", "orden": True,
        "enunciado": "Calcula el importe total gastado por cada cliente en pedidos no cancelados (NOMBRE y total redondeado a 2 decimales), ordenado de mayor a menor total.",
        "pista": "Une CLIENTES, PEDIDOS (estado <> 'CANCELADO') y LINEAS_PEDIDO sumando cantidad * precio_unit.",
        "solucion": "SELECT c.nombre, ROUND(SUM(l.cantidad * l.precio_unit), 2) AS total FROM clientes c JOIN pedidos p ON c.id_cliente = p.id_cliente JOIN lineas_pedido l ON p.id_pedido = l.id_pedido WHERE p.estado <> 'CANCELADO' GROUP BY c.id_cliente, c.nombre ORDER BY total DESC;",
    },
    # Nivel 4: Subconsultas y consultas avanzadas
    {
        "id": 16, "nivel": "Avanzado", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME y SAL de los empleados que cobran mas que el salario medio de toda la empresa, ordenados por SAL descendente y ENAME.",
        "pista": "WHERE sal > (SELECT AVG(sal) FROM emp)",
        "solucion": "SELECT ename, sal FROM emp WHERE sal > (SELECT AVG(sal) FROM emp) ORDER BY sal DESC, ename;",
    },
    {
        "id": 17, "nivel": "Avanzado", "esquema": "scott", "orden": True,
        "enunciado": "Muestra ENAME, DEPTNO y SAL de los empleados que tienen el salario maximo dentro de su propio departamento, ordenados por DEPTNO y ENAME.",
        "pista": "Usa una subconsulta correlacionada: WHERE sal = (SELECT MAX(sal) FROM emp e2 WHERE e2.deptno = e.deptno).",
        "solucion": "SELECT e.ename, e.deptno, e.sal FROM emp e WHERE e.sal = (SELECT MAX(e2.sal) FROM emp e2 WHERE e2.deptno = e.deptno) ORDER BY e.deptno, e.ename;",
    },
    {
        "id": 18, "nivel": "Avanzado", "esquema": "hr", "orden": True,
        "enunciado": "En HR, muestra LAST_NAME y SALARY de los empleados que trabajan en departamentos ubicados en 'Seattle' o 'Madrid', ordenados por LAST_NAME.",
        "pista": "Une EMPLOYEES, DEPARTMENTS y LOCATIONS (o usa IN con subconsulta).",
        "solucion": "SELECT e.last_name, e.salary FROM employees e JOIN departments d ON e.department_id = d.department_id JOIN locations l ON d.location_id = l.location_id WHERE l.city IN ('Seattle', 'Madrid') ORDER BY e.last_name;",
    },
    {
        "id": 19, "nivel": "Avanzado", "esquema": "tienda", "orden": True,
        "enunciado": "Muestra el NOMBRE de los clientes que todavia NO han realizado ningun pedido, ordenados por NOMBRE.",
        "pista": "Usa NOT EXISTS o LEFT JOIN ... WHERE p.id_pedido IS NULL.",
        "solucion": "SELECT c.nombre FROM clientes c WHERE NOT EXISTS (SELECT 1 FROM pedidos p WHERE p.id_cliente = c.id_cliente) ORDER BY c.nombre;",
    },
    {
        "id": 20, "nivel": "Avanzado", "esquema": "hr", "orden": True,
        "enunciado": "Muestra DEPARTMENT_NAME y el salario medio de cada departamento en HR cuya media supere los 10000, ordenado por media descendente.",
        "pista": "Une DEPARTMENTS y EMPLOYEES, agrupa por department_name y filtra con HAVING AVG(salary) > 10000.",
        "solucion": "SELECT d.department_name, ROUND(AVG(e.salary), 2) AS media FROM departments d JOIN employees e ON d.department_id = e.department_id GROUP BY d.department_name HAVING AVG(e.salary) > 10000 ORDER BY media DESC;",
    },
]


# ---------------------------------------------------------------------------
#  Validador estatico y de seguridad para ficheros .sql
# ---------------------------------------------------------------------------
def lint_sql_file(path: Path, strict: bool = False) -> int:
    if not path.is_file():
        print(c_red(f"[ERROR] No existe el fichero: {path}"), file=sys.stderr)
        return 1

    try:
        raw = path.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        print(c_red(f"[ERROR] No se pudo leer {path}: {exc}"), file=sys.stderr)
        return 1

    findings = []  # (tipo, linea, mensaje)

    # 1. Comprobacion lexica: comillas, comentarios y parentesis
    in_str = False
    str_line = 0
    in_blk = False
    blk_line = 0
    paren_stack = []
    clean_lines = []

    lines = raw.splitlines()
    for lineno, line in enumerate(lines, 1):
        i = 0
        n = len(line)
        clean_chars = []
        while i < n:
            ch = line[i]
            nxt = line[i + 1] if i + 1 < n else ""
            if in_blk:
                if ch == "*" and nxt == "/":
                    in_blk = False
                    i += 2
                    clean_chars.append("  ")
                    continue
                i += 1
                continue
            if in_str:
                if ch == "'":
                    if nxt == "'":
                        i += 2
                        continue
                    in_str = False
                    i += 1
                    clean_chars.append("'")
                    continue
                i += 1
                continue
            # Fuera de cadena y comentario
            if ch == "-" and nxt == "-":
                break
            if ch == "/" and nxt == "*":
                in_blk = True
                blk_line = lineno
                i += 2
                continue
            if ch == "'":
                in_str = True
                str_line = lineno
                clean_chars.append("'")
                i += 1
                continue
            if ch == "(":
                paren_stack.append(lineno)
            elif ch == ")":
                if not paren_stack:
                    findings.append(("ERROR", lineno, "Parentesis de cierre ')' sin apertura previa."))
                else:
                    paren_stack.pop()
            clean_chars.append(ch)
            i += 1
        clean_lines.append((lineno, "".join(clean_chars)))

    if in_str:
        findings.append(("ERROR", str_line, "Cadena de texto (comilla simple) sin cerrar."))
    if in_blk:
        findings.append(("ERROR", blk_line, "Comentario de bloque /* sin cerrar con */."))
    for pline in paren_stack:
        findings.append(("ERROR", pline, "Parentesis de apertura '(' sin cerrar."))

    # 2. Reglas de analisis sobre el codigo sin comentarios ni contenido de literales
    joined_clean = "\n".join(txt for _, txt in clean_lines)

    for lineno, txt in clean_lines:
        # Comparacion erronea con NULL
        if re.search(r"(=|!=|<>)\s*NULL\b", txt, re.IGNORECASE):
            findings.append(("AVISO", lineno, "Comparacion con '= NULL' o '<> NULL': en Oracle devuelve desconocido; usa 'IS NULL' o 'IS NOT NULL'."))
        # VARCHAR en lugar de VARCHAR2
        if re.search(r"\bVARCHAR\s*\(", txt, re.IGNORECASE):
            findings.append(("AVISO", lineno, "Uso de VARCHAR(...): en Oracle conviene usar VARCHAR2(...)."))
        # Credenciales en texto claro
        if re.search(r"\bIDENTIFIED\s+BY\s+(?!&|:\w)\S+", txt, re.IGNORECASE):
            findings.append(("SEGURIDAD", lineno, "Contrasena literal en 'IDENTIFIED BY': no subas este fichero a Git ni lo dejes con permisos amplios."))
        if re.search(r"\bCONNECT\s+[A-Za-z0-9_]+\s*/\s*[^\s@]+", txt, re.IGNORECASE):
            findings.append(("SEGURIDAD", lineno, "Credenciales en texto claro en orden CONNECT: usa 'CONNECT usuario@servicio' para que pida la clave de forma interactiva."))
        # Privilegios excesivos
        if re.search(r"\bGRANT\s+(?:DBA|ALL\s+PRIVILEGES|SYSDBA|SYSOPER)\b", txt, re.IGNORECASE):
            findings.append(("SEGURIDAD", lineno, "Concesion de privilegios amplios (DBA/ALL/SYSDBA): aplica principio de minimo privilegio salvo necesidad real."))
        if re.search(r"\bGRANT\b.*\bTO\s+PUBLIC\b", txt, re.IGNORECASE):
            findings.append(("SEGURIDAD", lineno, "Concesion de permisos a PUBLIC: cualquier usuario de la base de datos podra usar ese objeto."))
        if re.search(r"\bPASSWORD_LIFE_TIME\s+UNLIMITED\b", txt, re.IGNORECASE):
            findings.append(("SEGURIDAD", lineno, "Perfil con PASSWORD_LIFE_TIME UNLIMITED: aceptable en practicas locales, pero no recomendable en produccion."))
        # Operaciones destructivas
        if re.search(r"\b(?:DROP\s+USER|DROP\s+TABLE|DROP\s+PLUGGABLE|TRUNCATE\s+TABLE)\b", txt, re.IGNORECASE):
            findings.append(("AVISO", lineno, "Sentencia DDL destructiva (DROP/TRUNCATE): revisa el entorno antes de ejecutarla."))

    # 3. Analisis por sentencia (DELETE/UPDATE sin WHERE, PL/SQL sin '/')
    stmts = re.split(r";", joined_clean)
    line_cursor = 1
    for st in stmts:
        st_strip = st.strip()
        leading_nl = st[:len(st) - len(st.lstrip())].count("\n")
        start_line = line_cursor + leading_nl
        line_cursor += st.count("\n")
        if not st_strip:
            continue
        if re.match(r"^(?:/\s*)?DELETE\s+FROM\b", st_strip, re.IGNORECASE) and not re.search(r"\bWHERE\b", st_strip, re.IGNORECASE):
            findings.append(("SEGURIDAD", start_line, "DELETE sin clausula WHERE: borrara TODAS las filas de la tabla."))
        if re.match(r"^(?:/\s*)?UPDATE\s+[A-Za-z0-9_.\"]+\s+SET\b", st_strip, re.IGNORECASE) and not re.search(r"\bWHERE\b", st_strip, re.IGNORECASE):
            findings.append(("SEGURIDAD", start_line, "UPDATE sin clausula WHERE: modificara TODAS las filas de la tabla."))

    # Trigger con COMMIT/ROLLBACK sin AUTONOMOUS_TRANSACTION
    if re.search(r"\bCREATE\s+(?:OR\s+REPLACE\s+)?TRIGGER\b", joined_clean, re.IGNORECASE):
        if re.search(r"\b(?:COMMIT|ROLLBACK)\b", joined_clean, re.IGNORECASE) and not re.search(r"AUTONOMOUS_TRANSACTION", joined_clean, re.IGNORECASE):
            findings.append(("ERROR", 1, "Se detecto COMMIT/ROLLBACK junto a un TRIGGER sin PRAGMA AUTONOMOUS_TRANSACTION (producira ORA-04092)."))

    # Bloque PL/SQL sin '/' final
    if re.search(r"\b(?:CREATE\s+(?:OR\s+REPLACE\s+)?(?:PROCEDURE|FUNCTION|TRIGGER|PACKAGE)|DECLARE|BEGIN)\b", joined_clean, re.IGNORECASE):
        has_slash = any(line.strip() == "/" for _, line in clean_lines)
        if not has_slash:
            findings.append(("AVISO", len(lines), "El fichero contiene PL/SQL pero no tiene una linea con '/' para ejecutar el bloque en SQL*Plus/SQLcl."))

    # Resumen
    errs = [f for f in findings if f[0] == "ERROR"]
    secs = [f for f in findings if f[0] == "SEGURIDAD"]
    warns = [f for f in findings if f[0] == "AVISO"]

    print(c_bold(f"Analisis estatico: {path}"))
    if not findings:
        print(c_green("  [OK] Sin errores de sintaxis ni alertas de seguridad."))
        return 0

    for kind, ln, msg in sorted(findings, key=lambda x: (x[1], x[0])):
        tag = f"[{kind}]"
        if kind == "ERROR":
            tag = c_red(tag)
        elif kind == "SEGURIDAD":
            tag = c_yellow(tag)
        else:
            tag = c_cyan(tag)
        print(f"  {tag} linea {ln}: {msg}")

    print()
    print(f"Resumen: {len(errs)} error(es), {len(secs)} aviso(s) de seguridad, {len(warns)} advertencia(s).")
    if errs:
        return 1
    if strict and secs:
        return 2
    return 0


# ---------------------------------------------------------------------------
#  Formato de resultados tipo SQL*Plus
# ---------------------------------------------------------------------------
def format_table(headers, rows) -> str:
    if not headers:
        return ""
    str_rows = [[("NULL" if v is None else str(v)) for v in r] for r in rows]
    widths = [len(str(h)) for h in headers]
    for r in str_rows:
        for i, cell in enumerate(r):
            if len(cell) > widths[i]:
                widths[i] = min(len(cell), 60)

    def fmt_row(vals):
        out = []
        for i, v in enumerate(vals):
            cell = v if len(v) <= 60 else v[:57] + "..."
            out.append(cell.ljust(widths[i]))
        return " | ".join(out)

    sep = "-+-".join("-" * w for w in widths)
    lines = [c_bold(fmt_row([str(h) for h in headers])), sep]
    for r in str_rows:
        lines.append(fmt_row(r))
    return "\n".join(lines)


# ---------------------------------------------------------------------------
#  Clase principal del laboratorio
# ---------------------------------------------------------------------------
class OracleLab:
    def __init__(self, db_path: str, schema: str = "todos", progress_path: Path = None):
        self.db_path = db_path
        self.schema = schema
        self.progress_path = progress_path
        if db_path != ":memory:":
            Path(db_path).parent.mkdir(parents=True, exist_ok=True)
            try:
                os.chmod(Path(db_path).parent, 0o700)
            except OSError:
                pass
        first_time = (db_path == ":memory:") or (not Path(db_path).exists()) or (Path(db_path).stat().st_size == 0)
        self.conn = sqlite3.connect(db_path)
        self.conn.execute("PRAGMA foreign_keys = ON")
        register_oracle_functions(self.conn)
        if db_path != ":memory:":
            try:
                os.chmod(db_path, 0o600)
            except OSError:
                pass
        if first_time:
            self.load_schema(schema)
        else:
            # Asegura DUAL y vistas de diccionario
            self.conn.executescript(SCHEMA_BASE)

    def load_schema(self, which: str) -> None:
        self.conn.executescript(SCHEMA_BASE)
        w = which.lower()
        if w in ("scott", "todos", "all"):
            self.conn.executescript(SCHEMA_SCOTT)
        if w in ("hr", "todos", "all"):
            self.conn.executescript(SCHEMA_HR)
        if w in ("tienda", "todos", "all"):
            self.conn.executescript(SCHEMA_TIENDA)
        self.conn.commit()

    def execute_sql(self, sql: str, quiet: bool = False):
        sql = sql.strip()
        if not sql:
            return None
        # Quita punto y coma final
        if sql.endswith(";"):
            sql = sql[:-1].strip()

        # Atajos de estilo SQL*Plus
        m_desc = re.match(r"^(?:DESC|DESCRIBE)\s+([A-Za-z_][A-Za-z0-9_]*)$", sql, re.IGNORECASE)
        if m_desc:
            tbl = m_desc.group(1)
            cur = self.conn.execute(f'PRAGMA table_info("{tbl}")')
            cols = cur.fetchall()
            if not cols:
                print(c_red(f"ORA-04043: el objeto {tbl.upper()} no existe"))
                return None
            rows = [(c[1].upper(), c[2] or "TEXT", "NOT NULL" if c[3] else "", "PK" if c[5] else "") for c in cols]
            print(format_table(["COLUMNA", "TIPO", "NULO", "CLAVE"], rows))
            return rows

        if re.match(r"^(?:SHOW\s+TABLES|TABLAS)$", sql, re.IGNORECASE):
            return self.execute_sql("SELECT table_name FROM user_tables ORDER BY table_name", quiet=quiet)

        # CREATE OR REPLACE VIEW: elimina vista previa si existe
        m_view = re.match(r"^CREATE\s+OR\s+REPLACE\s+VIEW\s+([A-Za-z_][A-Za-z0-9_]*)", sql, re.IGNORECASE)
        if m_view:
            self.conn.execute(f'DROP VIEW IF EXISTS "{m_view.group(1)}"')

        translated = translate_oracle_sql(sql)
        t0 = time.perf_counter()
        try:
            cur = self.conn.execute(translated)
            elapsed = (time.perf_counter() - t0) * 1000
            if cur.description is not None:
                headers = [d[0] for d in cur.description]
                rows = cur.fetchall()
                if not quiet:
                    if rows:
                        print(format_table(headers, rows))
                    print(c_dim(f"\n{len(rows)} fila(s) en {elapsed:.1f} ms"))
                return rows
            else:
                if not re.match(r"^(?:BEGIN|COMMIT|ROLLBACK|SAVEPOINT)", translated, re.IGNORECASE):
                    self.conn.commit()
                if not quiet:
                    verb = translated.split()[0].upper() if translated.split() else "SQL"
                    if cur.rowcount >= 0 and verb in ("INSERT", "UPDATE", "DELETE"):
                        print(c_green(f"{cur.rowcount} fila(s) afectada(s) ({elapsed:.1f} ms)."))
                    else:
                        print(c_green(f"Sentencia ejecutada ({elapsed:.1f} ms)."))
                return []
        except (sqlite3.Error, ValueError) as exc:
            if not quiet:
                print(c_red(f"Error SQL: {exc}"))
            return None

    def run_file(self, path: Path) -> int:
        if not path.is_file():
            print(c_red(f"No existe el fichero: {path}"), file=sys.stderr)
            return 1
        text = path.read_text(encoding="utf-8", errors="replace")
        # Separa sentencias por ';' fuera de cadenas y comentarios simples
        statements = []
        buf = []
        in_str = False
        for line in text.splitlines():
            s = line.strip()
            if not in_str and (not s or s.startswith("--") or s == "/"):
                continue
            for i, ch in enumerate(line):
                if ch == "'":
                    in_str = not in_str
                if ch == ";" and not in_str:
                    stmt = "".join(buf).strip()
                    if stmt:
                        statements.append(stmt)
                    buf = []
                else:
                    buf.append(ch)
            buf.append("\n")
        rem = "".join(buf).strip()
        if rem:
            statements.append(rem)

        rc = 0
        for st in statements:
            res = self.execute_sql(st)
            if res is None:
                rc = 1
        return rc

    # --- Progreso de ejercicios ---
    def load_progress(self) -> set:
        if not self.progress_path or not self.progress_path.is_file():
            return set()
        try:
            data = json.loads(self.progress_path.read_text(encoding="utf-8"))
            return set(data.get("completados", []))
        except (OSError, ValueError):
            return set()

    def save_progress(self, done: set) -> None:
        if not self.progress_path:
            return
        self.progress_path.parent.mkdir(parents=True, exist_ok=True)
        self.progress_path.write_text(json.dumps({"completados": sorted(done)}, indent=2), encoding="utf-8")
        try:
            os.chmod(self.progress_path, 0o600)
        except OSError:
            pass

    def _norm_rows(self, rows, ordered: bool):
        norm = []
        for r in rows:
            nr = []
            for v in r:
                if isinstance(v, float):
                    nr.append(round(v, 2))
                elif isinstance(v, int):
                    nr.append(float(v) if False else v)
                else:
                    nr.append(v)
            norm.append(tuple(nr))
        if not ordered:
            norm.sort(key=lambda t: tuple("" if x is None else str(x) for x in t))
        return norm

    def check_exercise(self, ex_id: int, user_sql: str) -> bool:
        ex = next((e for e in EXERCISES if e["id"] == ex_id), None)
        if not ex:
            print(c_red(f"No existe el ejercicio {ex_id}."))
            return False
        # Ejecutamos sobre una base en memoria limpia para no depender de cambios previos
        mem = OracleLab(":memory:", schema="todos")
        expected = mem.execute_sql(ex["solucion"], quiet=True)
        actual = mem.execute_sql(user_sql, quiet=True)
        if actual is None:
            print(c_red("Tu consulta tiene un error de sintaxis o de ejecucion."))
            mem.execute_sql(user_sql, quiet=False)
            return False

        exp_n = self._norm_rows(expected, ex["orden"])
        act_n = self._norm_rows(actual, ex["orden"])
        # Permite equivalencia int vs float (p.ej. 2000 vs 2000.0)
        def eq_rows(a, b):
            if len(a) != len(b):
                return False
            for r1, r2 in zip(a, b):
                if len(r1) != len(r2):
                    return False
                for v1, v2 in zip(r1, r2):
                    if isinstance(v1, (int, float)) and isinstance(v2, (int, float)):
                        if abs(float(v1) - float(v2)) > 0.01:
                            return False
                    elif v1 != v2:
                        return False
            return True

        if eq_rows(exp_n, act_n):
            print(c_green(f"[CORRECTO] Ejercicio {ex_id} superado ({len(actual)} filas coinciden)."))
            done = self.load_progress()
            done.add(ex_id)
            self.save_progress(done)
            return True

        print(c_yellow(f"[NO COINCIDE] Tu consulta devolvio {len(actual)} fila(s); se esperaban {len(expected)}."))
        if actual:
            print("Primeras filas obtenidas:", actual[:3])
        print("Primeras filas esperadas:", expected[:3])
        print(c_dim(f"Usa 'PISTA {ex_id}' si necesitas ayuda o 'SOLUCION {ex_id}' para ver la solucion."))
        return False

    def print_exercises_list(self) -> None:
        done = self.load_progress()
        print(c_bold(f"Ejercicios de SQL Oracle ({len(done)}/{len(EXERCISES)} completados)"))
        print()
        last_lvl = None
        for ex in EXERCISES:
            if ex["nivel"] != last_lvl:
                last_lvl = ex["nivel"]
                print(c_cyan(f"--- {last_lvl} ---"))
            mark = c_green("[OK]") if ex["id"] in done else "[  ]"
            print(f"  {mark} {ex['id']:2d}. ({ex['esquema'].upper()}) {ex['enunciado']}")
        print()
        print("Para resolver uno escribe:  EJERCICIO <numero>")
        print("O directamente:             PISTA <n>  |  SOLUCION <n>")

    def interactive_exercise(self, ex_id: int) -> None:
        ex = next((e for e in EXERCISES if e["id"] == ex_id), None)
        if not ex:
            print(c_red(f"No existe el ejercicio {ex_id} (1 a {len(EXERCISES)})."))
            return
        print()
        print(c_bold(f"Ejercicio {ex['id']} [{ex['nivel']} · esquema {ex['esquema'].upper()}]"))
        print(ex["enunciado"])
        print(c_dim("Escribe tu consulta terminada en ';' (o 'pista', 'solucion', 'volver'):"))
        while True:
            buf = []
            while True:
                prompt = f"ej{ex_id}> " if not buf else "   -> "
                try:
                    line = input(prompt)
                except (EOFError, KeyboardInterrupt):
                    print()
                    return
                s = line.strip()
                if not buf:
                    low = s.lower()
                    if low in ("volver", "salir", "exit", "q"):
                        return
                    if low == "pista":
                        print(c_cyan("Pista: " + ex["pista"]))
                        continue
                    if low == "solucion":
                        print(c_yellow("Solucion: " + ex["solucion"]))
                        continue
                    if not s:
                        continue
                buf.append(line)
                if s.endswith(";"):
                    break
            sql = "\n".join(buf)
            if self.check_exercise(ex_id, sql):
                return

    def repl(self) -> None:
        print(c_bold(f"Laboratorio SQL ligero (sintaxis Oracle) · v{VERSION}"))
        print("Motor local sin Docker (<15 MB de RAM). Esquemas cargados: SCOTT (EMP, DEPT, SALGRADE),")
        print("HR (EMPLOYEES, DEPARTMENTS, JOBS, LOCATIONS) y TIENDA (CLIENTES, PRODUCTOS, PEDIDOS).")
        print(c_dim("Nota: emula sintaxis SQL de Oracle sobre SQLite. Para PL/SQL avanzado o DBA usa Docker o Oracle remoto."))
        print("Comandos: TABLAS · DESC <tabla> · EJERCICIOS · EJERCICIO <n> · @archivo.sql · RESET · AYUDA · SALIR")
        print()

        buf = []
        while True:
            prompt = "SQL> " if not buf else "  2> "
            try:
                line = input(prompt)
            except EOFError:
                print()
                break
            except KeyboardInterrupt:
                print()
                buf = []
                continue

            s = line.strip()
            if not buf:
                if not s:
                    continue
                low = s.lower()
                if low in ("salir", "exit", "quit", "q"):
                    break
                if low in ("ayuda", "help", "?"):
                    print(
                        "  SELECT ... ;             Ejecuta SQL (DUAL, NVL, DECODE, TO_CHAR, TO_DATE, TRUNC...)\n"
                        "  TABLAS                   Lista todas las tablas disponibles\n"
                        "  DESC <tabla>             Muestra columnas y claves de una tabla\n"
                        "  ESQUEMA <scott|hr|tienda|todos>  Recarga un esquema de ejemplo\n"
                        "  EJERCICIOS               Lista los 20 ejercicios autocorregidos\n"
                        "  EJERCICIO <n>            Resuelve y comprueba el ejercicio n\n"
                        "  PISTA <n> / SOLUCION <n> Muestra pista o solucion del ejercicio n\n"
                        "  @ruta/script.sql         Ejecuta un fichero .sql\n"
                        "  RESET                    Restaura las tablas a su estado inicial\n"
                        "  SALIR                    Cierra el laboratorio"
                    )
                    continue
                if low == "ejercicios":
                    self.print_exercises_list()
                    continue
                m_ex = re.match(r"^(?:ejercicio|ej)\s+(\d+)$", low)
                if m_ex:
                    self.interactive_exercise(int(m_ex.group(1)))
                    continue
                m_hint = re.match(r"^pista\s+(\d+)$", low)
                if m_hint:
                    ex = next((e for e in EXERCISES if e["id"] == int(m_hint.group(1))), None)
                    print(c_cyan("Pista: " + ex["pista"]) if ex else c_red("Ejercicio no encontrado."))
                    continue
                m_sol = re.match(r"^solucion\s+(\d+)$", low)
                if m_sol:
                    ex = next((e for e in EXERCISES if e["id"] == int(m_sol.group(1))), None)
                    print(c_yellow("Solucion: " + ex["solucion"]) if ex else c_red("Ejercicio no encontrado."))
                    continue
                m_sch = re.match(r"^esquema\s+(\w+)$", low)
                if m_sch:
                    self.load_schema(m_sch.group(1))
                    print(c_green(f"Esquema '{m_sch.group(1)}' cargado."))
                    continue
                if low == "reset":
                    self.load_schema("todos")
                    print(c_green("Tablas restauradas a su estado inicial."))
                    continue
                if s.startswith("@"):
                    self.run_file(Path(s[1:].strip()))
                    continue
                if re.match(r"^(?:desc|describe)\s+\w+$", low) or low in ("tablas", "show tables"):
                    self.execute_sql(s)
                    continue

            buf.append(line)
            if s.endswith(";"):
                full_sql = "\n".join(buf)
                buf = []
                self.execute_sql(full_sql)


def default_data_dir() -> Path:
    if os.name == "nt":
        base = os.environ.get("LOCALAPPDATA") or str(Path.home())
        return Path(base) / "oracle-db" / "laboratorio"
    xdg = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local" / "share")
    return Path(xdg) / "oracle-db" / "laboratorio"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="oracle_lab",
        description="Laboratorio SQL ligero compatible con sintaxis Oracle (sin Docker) y validador de scripts .sql.",
    )
    parser.add_argument("--db", default="", help="Ruta de la base local SQLite (usa :memory: para no ocupar disco)")
    parser.add_argument("--esquema", default="todos", choices=["scott", "hr", "tienda", "todos"], help="Esquema inicial")
    parser.add_argument("--exec", dest="exec_sql", default="", help="Ejecuta una consulta SQL y sale")
    parser.add_argument("--archivo", default="", help="Ejecuta un fichero .sql contra el laboratorio")
    parser.add_argument("--ejercicios", action="store_true", help="Muestra la lista de ejercicios y entra en modo practica")
    parser.add_argument("--comprobar", nargs=2, metavar=("NUM", "SQL"), help="Comprueba una solucion para el ejercicio NUM")
    parser.add_argument("--validar", metavar="FICHERO", help="Analiza sintaxis y seguridad de un fichero .sql sin ejecutarlo")
    parser.add_argument("--estricto", action="store_true", help="Con --validar, devuelve error si hay avisos de seguridad")
    parser.add_argument("--reset", action="store_true", help="Restaura las tablas del laboratorio antes de empezar")
    args = parser.parse_args(argv)

    if args.validar:
        return lint_sql_file(Path(args.validar), strict=args.estricto)

    data_dir = default_data_dir()
    db_path = args.db or str(data_dir / "practicas.db")
    prog_path = None if db_path == ":memory:" else (data_dir / "progreso.json")

    lab = OracleLab(db_path=db_path, schema=args.esquema, progress_path=prog_path)
    if args.reset:
        lab.load_schema(args.esquema)

    if args.comprobar:
        ex_num = int(args.comprobar[0])
        return 0 if lab.check_exercise(ex_num, args.comprobar[1]) else 1

    if args.exec_sql:
        res = lab.execute_sql(args.exec_sql)
        return 0 if res is not None else 1

    if args.archivo:
        return lab.run_file(Path(args.archivo))

    if args.ejercicios:
        lab.print_exercises_list()
        if sys.stdin.isatty():
            lab.repl()
        return 0

    lab.repl()
    return 0


if __name__ == "__main__":
    sys.exit(main())
