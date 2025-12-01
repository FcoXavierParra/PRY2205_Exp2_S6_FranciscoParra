/* CASO 1: Reportería de Asesorías */

prompt === * Informe de profesionales con asesorías en Banca y Retail * ===
SELECT
       p.id_profesional                                         AS ID,
       p.appaterno || ' ' || p.apmaterno || ' ' || p.nombre     AS PROFESIONAL,
       NVL(b.nro_asesoria_banca ,0)                             AS NRO_ASESORIA_BANCA,
       TO_CHAR(NVL(b.monto_total_banca,0),
               '$999G999G999G999')                              AS MONTO_TOTAL_BANCA,
       NVL(r.nro_asesoria_retail,0)                             AS NRO_ASESORIA_RETAIL,
       TO_CHAR(NVL(r.monto_total_retail,0),
               '$999G999G999G999')                              AS MONTO_TOTAL_RETAIL,
       NVL(b.nro_asesoria_banca ,0)
       + NVL(r.nro_asesoria_retail,0)                           AS TOTAL_ASESORIAS,
       TO_CHAR( NVL(b.monto_total_banca ,0)
              + NVL(r.monto_total_retail,0),
               '$999G999G999G999')                              AS TOTAL_HONORARIOS
FROM   profesional p
       /* Subconsulta con operador SET para obtener
          los profesionales que tienen asesorías en ambos sectores */
       JOIN (
              SELECT id_profesional
              FROM (
                      SELECT a.id_profesional
                      FROM   asesoria a
                             JOIN empresa e
                               ON a.cod_empresa = e.cod_empresa
                      WHERE  e.cod_sector = 3             -- Banca
                      AND    a.fin_asesoria <= TRUNC(SYSDATE)
                      INTERSECT
                      SELECT a.id_profesional
                      FROM   asesoria a
                             JOIN empresa e
                               ON a.cod_empresa = e.cod_empresa
                      WHERE  e.cod_sector = 4             -- Retail
                      AND    a.fin_asesoria <= TRUNC(SYSDATE)
                   )
            ) pr
            ON pr.id_profesional = p.id_profesional
       /* Agregados para sector Banca */
       LEFT JOIN (
              SELECT a.id_profesional,
                     COUNT(*)                      AS nro_asesoria_banca,
                     ROUND(SUM(a.honorario))      AS monto_total_banca
              FROM   asesoria a
                     JOIN empresa e
                       ON a.cod_empresa = e.cod_empresa
              WHERE  e.cod_sector = 3
              AND    a.fin_asesoria <= TRUNC(SYSDATE)
              GROUP BY a.id_profesional
            ) b
         ON p.id_profesional = b.id_profesional
       /* Agregados para sector Retail */
       LEFT JOIN (
              SELECT a.id_profesional,
                     COUNT(*)                      AS nro_asesoria_retail,
                     ROUND(SUM(a.honorario))      AS monto_total_retail
              FROM   asesoria a
                     JOIN empresa e
                       ON a.cod_empresa = e.cod_empresa
              WHERE  e.cod_sector = 4
              AND    a.fin_asesoria <= TRUNC(SYSDATE)
              GROUP BY a.id_profesional
            ) r
         ON p.id_profesional = r.id_profesional
ORDER BY p.id_profesional;

prompt === CASO 2: Resumen de Honorarios ===

/* 1) Crear tabla de reporte (DDL) */
DROP TABLE REPORTE_MES CASCADE CONSTRAINTS;

CREATE TABLE REPORTE_MES (
    ID_PROF               NUMBER(10),
    NOMBRE_COMPLETO       VARCHAR2(60),
    NOMBRE_PROFESION      VARCHAR2(25),
    NOM_COMUNA            VARCHAR2(20),
    NRO_ASESORIAS         NUMBER(5),
    MONTO_TOTAL_HONORARIOS NUMBER(12),
    PROMEDIO_HONORARIO    NUMBER(12),
    HONORARIO_MINIMO      NUMBER(12),
    HONORARIO_MAXIMO      NUMBER(12)
);

/* 2) Poblar la tabla con asesorías finalizadas en abril del año pasado (DML) */
INSERT INTO REPORTE_MES (
       ID_PROF,
       NOMBRE_COMPLETO,
       NOMBRE_PROFESION,
       NOM_COMUNA,
       NRO_ASESORIAS,
       MONTO_TOTAL_HONORARIOS,
       PROMEDIO_HONORARIO,
       HONORARIO_MINIMO,
       HONORARIO_MAXIMO )
SELECT
       p.id_profesional                                        AS ID_PROF,
       p.appaterno || ' ' || p.apmaterno || ' ' || p.nombre    AS NOMBRE_COMPLETO,
       pr.nombre_profesion                                     AS NOMBRE_PROFESION,
       c.nom_comuna                                            AS NOM_COMUNA,
       COUNT(*)                                                AS NRO_ASESORIAS,
       ROUND(SUM(a.honorario))                                 AS MONTO_TOTAL_HONORARIOS,
       ROUND(AVG(a.honorario))                                 AS PROMEDIO_HONORARIO,
       MIN(a.honorario)                                        AS HONORARIO_MINIMO,
       MAX(a.honorario)                                        AS HONORARIO_MAXIMO
FROM   asesoria a
       JOIN profesional p ON a.id_profesional = p.id_profesional
       JOIN profesion  pr ON p.cod_profesion = pr.cod_profesion
       JOIN comuna     c  ON p.cod_comuna   = c.cod_comuna
WHERE  EXTRACT(MONTH FROM a.fin_asesoria) = 4
AND    EXTRACT(YEAR  FROM a.fin_asesoria)
          = EXTRACT(YEAR FROM SYSDATE) - 1   -- abril del año pasado
GROUP BY
       p.id_profesional,
       p.appaterno,
       p.apmaterno,
       p.nombre,
       pr.nombre_profesion,
       c.nom_comuna
ORDER BY
       p.id_profesional;

COMMIT;

/* 3) Consulta final para mostrar el reporte (como en Figura 3) */
SELECT *
FROM   REPORTE_MES
ORDER BY ID_PROF;


prompt === CASO 3: Modificación de Honorarios ===
prompt === ===
prompt === 1) Reporte ANTES de la modificación (Figura 4) ===

SELECT
       ROUND(t.total_honorario)  AS HONORARIO,
       p.id_profesional          AS ID_PROFESIONAL,
       p.numrun_prof             AS NUMRUN_PROF,
       p.sueldo                  AS SUELDO
FROM   profesional p
       JOIN (
              SELECT a.id_profesional,
                     SUM(NVL(a.honorario,0)) AS total_honorario
              FROM   asesoria a
              WHERE  EXTRACT(MONTH FROM a.fin_asesoria) = 3
              AND    EXTRACT(YEAR  FROM a.fin_asesoria)
                         = EXTRACT(YEAR FROM SYSDATE) - 1  -- marzo del año pasado
              GROUP BY a.id_profesional
            ) t
         ON p.id_profesional = t.id_profesional
ORDER BY p.id_profesional;


prompt === ===
prompt === 2) Actualización de sueldos según total de honorarios (DML) ===

UPDATE profesional p
SET    p.sueldo = p.sueldo *
       (
          SELECT CASE
                    WHEN total_honorario < 1000000
                         THEN 1.10      -- +10%
                    ELSE       1.15      -- +15%
                 END
          FROM (
                  SELECT a.id_profesional,
                         SUM(NVL(a.honorario,0)) AS total_honorario
                  FROM   asesoria a
                  WHERE  EXTRACT(MONTH FROM a.fin_asesoria) = 3
                  AND    EXTRACT(YEAR  FROM a.fin_asesoria)
                           = EXTRACT(YEAR FROM SYSDATE) - 1
                  GROUP BY a.id_profesional
               ) t
          WHERE t.id_profesional = p.id_profesional
       )
WHERE EXISTS (
          SELECT 1
          FROM   asesoria a
          WHERE  a.id_profesional = p.id_profesional
          AND    EXTRACT(MONTH FROM a.fin_asesoria) = 3
          AND    EXTRACT(YEAR  FROM a.fin_asesoria)
                   = EXTRACT(YEAR FROM SYSDATE) - 1
       );

COMMIT;


prompt === ===
prompt === 3) Reporte DESPUÉS de la modificación (Figura 5) ===

SELECT
       ROUND(t.total_honorario)  AS HONORARIO,
       p.id_profesional          AS ID_PROFESIONAL,
       p.numrun_prof             AS NUMRUN_PROF,
       p.sueldo                  AS SUELDO
FROM   profesional p
       JOIN (
              SELECT a.id_profesional,
                     SUM(NVL(a.honorario,0)) AS total_honorario
              FROM   asesoria a
              WHERE  EXTRACT(MONTH FROM a.fin_asesoria) = 3
              AND    EXTRACT(YEAR  FROM a.fin_asesoria)
                         = EXTRACT(YEAR FROM SYSDATE) - 1
              GROUP BY a.id_profesional
            ) t
         ON p.id_profesional = t.id_profesional
ORDER BY p.id_profesional;
