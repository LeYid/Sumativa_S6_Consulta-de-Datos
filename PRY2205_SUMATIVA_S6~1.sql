-- ============================================
-- Caso 1: Se calculo cuanto dinero recaudó cada médico, solo del año anterior al actual. 
-- Se excluye ciertos cargos descritos en el enunciado. 
-- Se agrupa por médico y se guarda en una nueva tabla (Recaudaciones).

-- ============================================

CREATE TABLE RECAUDACION_BONOS_MEDICOS AS
SELECT 
    m.rut_med AS rut_medico,

    -- Nombre completo
    INITCAP(m.pnombre || ' ' || m.apaterno || ' ' || m.amaterno) AS nombre_medico,

    -- Total recaudado
    ROUND(SUM(NVL(bc.costo, 0))) AS total_recaudado,

    uc.nombre AS unidad_medica

FROM medico m

JOIN bono_consulta bc 
    ON m.rut_med = bc.rut_med

JOIN unidad_consulta uc 
    ON m.uni_id = uc.uni_id

JOIN cargo c 
    ON m.car_id = c.car_id

WHERE 
    -- Año anterior dinámico
    EXTRACT(YEAR FROM bc.fecha_bono) = EXTRACT(YEAR FROM SYSDATE) - 1

    -- Exclusión por CAR_ID (IMPORTANTE)
    AND m.car_id NOT IN (100, 500, 600)

GROUP BY 
    m.rut_med,
    m.pnombre,
    m.apaterno,
    m.amaterno,
    uc.nombre

ORDER BY 
    total_recaudado ASC;
    
    -- ============================================
    -- Caso 2: Se encuentran los bonos no pagados y se agrupan por especialidad.
    -- Se calculan la cantidad de bonos, la suma de los costos (pérdida) y fecha más antigua
    -- Se clasifica lo cobrable (año actual o anterior) e incobrable (más antiguos)
    -- Se utiliza SUBCONSULTA + operador SET
    
    -- ============================================
    
    SELECT 
    UPPER(em.nombre) AS especialidad_medica,

    COUNT(bc.id_bono) AS cantidad_bonos,

    -- Monto pérdida
    '$' || TO_CHAR(ROUND(SUM(NVL(bc.costo,0))), '999G999G999') AS monto_perdida,

    -- Fecha más antigua
    MIN(bc.fecha_bono) AS fecha_bono,

    -- Estado de cobro (condicional)
    CASE 
        WHEN EXTRACT(YEAR FROM MIN(bc.fecha_bono)) >= EXTRACT(YEAR FROM SYSDATE) - 1 
        THEN 'COBRABLE'
        ELSE 'INCOBRABLE'
    END AS estado_de_cobro

FROM bono_consulta bc

JOIN det_especialidad_med dem 
    ON bc.rut_med = dem.rut_med

JOIN especialidad_medica em 
    ON dem.esp_id = em.esp_id

WHERE 
    -- SUBCONSULTA con operador SET
    bc.id_bono NOT IN (
        SELECT id_bono 
        FROM pagos
    )

GROUP BY 
    em.nombre

ORDER BY 
    cantidad_bonos ASC,
    SUM(bc.costo) DESC;
    
    
    -- ============================================
-- Caso 3: Proyección Presupuestaria
-- Se calcula cantidad y monto de bonos por paciente
-- Se filtra según promedio del año anterior
-- Se insertan los resultados en tabla final
-- ============================================

INSERT INTO CANT_BONOS_PACIENTES_ANNIO (
    annio_calculo,
    pac_run,
    dv_run,
    edad,
    cantidad_bonos,
    monto_total_bonos,
    sistema_salud
)

SELECT 
    max_anio.annio_calculo,

    p.pac_run,
    p.dv_run,

    TRUNC(MONTHS_BETWEEN(SYSDATE, p.fecha_nacimiento)/12) AS edad,

    COUNT(bc.id_bono) AS cantidad_bonos,

    ROUND(SUM(NVL(bc.costo,0))) AS monto_total_bonos,

    s.descripcion AS sistema_salud

FROM paciente p

-- 🔥 Subconsulta separada (esto evita el error)
CROSS JOIN (
    SELECT MAX(EXTRACT(YEAR FROM fecha_bono)) AS annio_calculo
    FROM bono_consulta
) max_anio

LEFT JOIN bono_consulta bc 
    ON p.pac_run = bc.pac_run
    AND EXTRACT(YEAR FROM bc.fecha_bono) = max_anio.annio_calculo

LEFT JOIN salud s 
    ON p.sal_id = s.sal_id

GROUP BY 
    max_anio.annio_calculo,
    p.pac_run,
    p.dv_run,
    p.fecha_nacimiento,
    s.descripcion

HAVING 
    COUNT(bc.id_bono) <= (
        SELECT ROUND(AVG(total_bonos))
        FROM (
            SELECT COUNT(*) AS total_bonos
            FROM bono_consulta
            WHERE EXTRACT(YEAR FROM fecha_bono) = (
                SELECT MAX(EXTRACT(YEAR FROM fecha_bono)) 
                FROM bono_consulta
            ) - 1
            GROUP BY pac_run
        )
    )

ORDER BY 
    monto_total_bonos ASC,
    edad DESC;

COMMIT;
