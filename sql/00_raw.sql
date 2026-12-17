-- =====================================================================
-- 00_raw.sql
-- Capa RAW: lectura de los archivos fuente tal como vienen.
-- Se leen todas las columnas como texto (all_varchar) para que DuckDB
-- no "adivine" tipos y no se pierdan valores con formatos mezclados
-- (por ejemplo fechas con '/' y con '-', u horas con ':' y con '.').
-- Ejecutar desde la raíz del repositorio.
-- =====================================================================

CREATE OR REPLACE VIEW raw_transacciones AS
SELECT *
FROM read_csv('data/db_transac.csv', header = true, all_varchar = true);

-- El maestro de MCG viene en Excel. Lo convertí a CSV (data/mcg_list.csv)
-- para no depender de la extensión 'excel' de DuckDB.
-- Si se prefiere leer el .xlsx directamente:
--   INSTALL excel; LOAD excel;
--   SELECT * FROM read_xlsx('data/mcg_list.xlsx');
CREATE OR REPLACE VIEW raw_mcg AS
SELECT *
FROM read_csv('data/mcg_list.csv', header = true, all_varchar = true);
