-- =====================================================================
-- 01_staging.sql
-- Capa STAGING: limpieza y estandarización de la base transaccional.
--
-- Problemas detectados en el perfilamiento (ver sql/09_calidad_datos.sql):
--   1. product_type escrito de 6 formas: Credit / Credito / Crédito,
--      Debit / Debito / Débito.
--   2. Países con ortografía mixta: Brasil/Brazil, México/Mexico,
--      Perú/Peru, Panamá/Panama, República/Republica Dominicana.
--   3. Fechas en dos formatos: dd/mm/yyyy y dd-mm-yyyy.
--   4. Horas en dos formatos: hh:mm:ss y hh.mm.ss.
--   5. mcg_id = 35 no existe en el maestro de MCG (12.000 transacciones).
--   6. Montos negativos (~2.400 registros): se tratan como devoluciones.
--   7. is_xb no es consistente con ctry_card vs ctry_mrch, por lo que la
--      condición de "compra internacional" se recalcula con los países.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Dimensión de países: nombre canónico (en español) y región.
-- La llave de cruce es el nombre en minúscula y sin tildes, así
-- 'Perú' y 'Peru' caen en la misma fila. 'brazil' se mapea aparte
-- porque no es solo un tema de tildes sino de idioma.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_pais AS
SELECT * FROM (VALUES
    ('argentina',            'Argentina',            'Sudamérica'),
    ('bolivia',              'Bolivia',              'Sudamérica'),
    ('brasil',               'Brasil',               'Sudamérica'),
    ('brazil',               'Brasil',               'Sudamérica'),
    ('chile',                'Chile',                'Sudamérica'),
    ('colombia',             'Colombia',             'Sudamérica'),
    ('ecuador',              'Ecuador',              'Sudamérica'),
    ('paraguay',             'Paraguay',             'Sudamérica'),
    ('peru',                 'Perú',                 'Sudamérica'),
    ('uruguay',              'Uruguay',              'Sudamérica'),
    ('mexico',               'México',               'Norteamérica'),
    ('costa rica',           'Costa Rica',           'Centroamérica'),
    ('el salvador',          'El Salvador',          'Centroamérica'),
    ('guatemala',            'Guatemala',            'Centroamérica'),
    ('honduras',             'Honduras',             'Centroamérica'),
    ('nicaragua',            'Nicaragua',            'Centroamérica'),
    ('panama',               'Panamá',               'Centroamérica'),
    ('republica dominicana', 'República Dominicana', 'Caribe')
) AS t(pais_key, pais, region);

-- ---------------------------------------------------------------------
-- Maestro de MCG tipado + fila explícita para el código huérfano.
-- Prefiero agregar un "Sin categoría" a perder 12.000 transacciones
-- con un INNER JOIN: así los totales cuadran con la base original.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_mcg AS
SELECT CAST(mcg AS INTEGER) AS mcg_id,
       TRIM(mcg_name)       AS mcg_name
FROM raw_mcg;

-- ---------------------------------------------------------------------
-- Tabla limpia de transacciones.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE stg_transacciones AS
WITH base AS (
    SELECT
        CAST(card_id AS BIGINT)                                   AS card_id,
        TRIM(product_name)                                        AS product_name,

        -- Tipo de producto: se compara sin tildes y en minúscula, y se
        -- clasifica por prefijo para cubrir español e inglés.
        CASE
            WHEN lower(strip_accents(TRIM(product_type))) LIKE 'cred%' THEN 'Crédito'
            WHEN lower(strip_accents(TRIM(product_type))) LIKE 'deb%'  THEN 'Débito'
            WHEN lower(strip_accents(TRIM(product_type))) LIKE 'prep%' THEN 'Prepago'
            ELSE 'No identificado'
        END                                                       AS product_type,

        CAST(amt AS DECIMAL(12, 2))                               AS amt,
        CAST(is_xb AS INTEGER)                                    AS is_xb_original,
        CAST(is_contactless AS INTEGER)                           AS is_contactless,

        -- Fecha: se unifica el separador a '/' y se parsea como dd/mm/yyyy.
        CAST(strptime(replace(TRIM(prch_date), '-', '/'), '%d/%m/%Y') AS DATE)
                                                                  AS prch_date,
        -- Hora: se unifica el separador a ':'.
        CAST(replace(TRIM(prch_time), '.', ':') AS TIME)          AS prch_time,

        lower(strip_accents(TRIM(ctry_card)))                     AS ctry_card_key,
        lower(strip_accents(TRIM(ctry_mrch)))                     AS ctry_mrch_key,
        TRIM(mrch)                                                AS mrch,
        CAST(mcg_id AS INTEGER)                                   AS mcg_id
    FROM raw_transacciones
)
SELECT
    b.card_id,
    b.product_name,
    b.product_type,
    b.amt,
    -- Separación compra / devolución para poder usar una u otra según
    -- el indicador (ver README, sección de supuestos).
    CASE WHEN b.amt >= 0 THEN 'Compra' ELSE 'Devolución' END      AS tipo_movimiento,
    b.is_contactless,
    b.prch_date,
    b.prch_time,
    year(b.prch_date)                                             AS anio,
    month(b.prch_date)                                            AS mes,
    'Q' || quarter(b.prch_date) || '-' || year(b.prch_date)       AS trimestre,
    pc.pais                                                       AS ctry_card,
    pc.region                                                     AS region_card,
    pm.pais                                                       AS ctry_mrch,
    pm.region                                                     AS region_mrch,
    -- Flag internacional recalculado a partir de los países ya limpios.
    CASE WHEN pc.pais <> pm.pais THEN 1 ELSE 0 END                AS is_xb,
    b.is_xb_original,
    b.mrch,
    b.mcg_id,
    COALESCE(m.mcg_name, 'Sin categoría (MCG ' || b.mcg_id || ')') AS mcg_name
FROM base b
LEFT JOIN dim_pais pc ON pc.pais_key = b.ctry_card_key
LEFT JOIN dim_pais pm ON pm.pais_key = b.ctry_mrch_key
LEFT JOIN dim_mcg  m  ON m.mcg_id    = b.mcg_id;
