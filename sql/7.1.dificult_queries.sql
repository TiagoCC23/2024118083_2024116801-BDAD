--psql -U postgres -d hotel_db -f sql/7.1.dificult_queries.sql
\c hotel_db
\encoding UTF8

-- =========================================================================
-- Q01 | Quartos disponíveis num intervalo de datas (Tiago)
-- Regras: data_inicio < data_fim; sem sobreposição (permite back-to-back);
--         ignora reservas 'cancelada' e quartos 'em_manutencao'.
-- SQL: Múltiplos JOIN + NOT EXISTS
-- =========================================================================
SELECT h.nome_hotel, q.num_quarto, q.piso, tq.nome_tipo AS tipo_quarto, tq.capacidade_maxima, tq.preco_noite
FROM quarto AS q
JOIN hotel AS h -- JOIN sem nada, porque todos os quartos pertencem a um hotel e tem tipo
    ON q.id_hotel = h.id_hotel
JOIN tipo_quarto AS tq
    ON q.id_tipo_quarto = tq.id_tipo_quarto
WHERE q.estado_manutencao IN ('livre_limpo', 'em_limpeza')
  AND NOT EXISTS ( -- Subquery NOT EXISTS evita duplicar quartos quando há várias reservas; só descarta se houver sobreposição
      SELECT 1
      FROM reserva_quarto AS rq
      JOIN reserva AS r
          ON r.id_reserva = rq.id_reserva
      WHERE rq.id_quarto = q.id_quarto
        AND r.estado_reserva <> 'cancelada'
        AND r.data_checkin < DATE '2026-12-28'   -- data_fim pretendida
        AND r.data_checkout > DATE '2026-12-23'  -- data_inicio pretendida
  )
ORDER BY tq.preco_noite, h.nome_hotel, q.num_quarto;

-- =========================================================================
-- Q02 | Histórico de reservas de um cliente (Ray | Simples)
-- Regras: filtra por cliente (id, NIF ou email); mostra hotel, quarto(s)
--         e estado, ordenado por data mais recente.
-- SQL: Múltiplos JOIN + seleção, projeção e ordenação
-- =========================================================================


-- =========================================================================
-- Q03 | Faturação por método de pagamento num mês (Ray | Intermédia)
-- Regras: apenas estado_pagamento = 'pago' com data_pagamento no mês;
--         filtra métodos com faturação acima de um mínimo (se aplicável).
-- SQL: SUM / COUNT + GROUP BY + HAVING
-- =========================================================================


-- =========================================================================
-- Q04 | Número de reservas por serviço adicional (Ray | Simples)
-- Regras: conta reservas distintas e inclui serviços com 0 usos
--         (ex.: 'Late Check-out').
-- SQL: LEFT JOIN + COUNT(DISTINCT ...) + GROUP BY
-- =========================================================================


-- =========================================================================
-- Q05 | Taxa de ocupação por tipo de quarto num período (Tiago)
-- Regras: recorta estadias ao período (LEAST/GREATEST); ignora 'cancelada'
--         e quartos 'em_manutencao'; divide noites ocupadas pelas disponíveis.
-- SQL: CTE (WITH) + LEAST/GREATEST + GROUP BY
-- =========================================================================
WITH periodo AS ( -- Cria uma tabela auxiliar periodo para descobrirmos a taxa de ocupação
    SELECT -- intervalo de análise
        DATE '2026-07-01' AS data_inicio,
        DATE '2026-08-01' AS data_fim
),
capacidade_por_tipo AS (
    SELECT tq.id_tipo_quarto, tq.nome_tipo AS tipo_quarto, 
        COUNT(q.id_quarto) AS total_quartos
    FROM tipo_quarto AS tq
    LEFT JOIN quarto AS q -- LEFT JOIN, pois mantém os tipos de quarto mesmo que não tenham quartos utilizáveis
        ON tq.id_tipo_quarto = q.id_tipo_quarto
       AND q.estado_manutencao IN ('livre_limpo', 'em_limpeza')
    GROUP BY tq.id_tipo_quarto, tq.nome_tipo
),
noites_por_tipo AS (
    SELECT q.id_tipo_quarto,
        SUM( -- LEAST/GREATEST para impedir evitar as estadias que atravessam o início ou o fim do mês
            LEAST(r.data_checkout, p.data_fim)
            - GREATEST(r.data_checkin, p.data_inicio)
        ) AS noites_ocupadas
    FROM reserva AS r
    JOIN reserva_quarto AS rq -- JOIN pois só interessam as reservas com quartos reais associados
        ON r.id_reserva = rq.id_reserva
    JOIN quarto AS q
        ON rq.id_quarto = q.id_quarto
    CROSS JOIN periodo AS p --CROSS JOIN, porque o periodo só tem 1 linha e este cola as 2 datas sem duplicar
    WHERE r.data_checkin < p.data_fim
      AND r.data_checkout > p.data_inicio
      AND r.estado_reserva IN ('pendente', 'confirmada', 'concluida')
      AND q.estado_manutencao IN ('livre_limpo', 'em_limpeza')
    GROUP BY q.id_tipo_quarto
) SELECT cpt.tipo_quarto, cpt.total_quartos, cpt.total_quartos * (p.data_fim - p.data_inicio)
    AS noites_disponiveis,
    COALESCE(npt.noites_ocupadas, 0) AS noites_ocupadas,
    ROUND(
        (COALESCE(npt.noites_ocupadas, 0) * 100.0)
        / NULLIF(cpt.total_quartos * (p.data_fim - p.data_inicio), 0),
        2
    ) AS taxa_ocupacao_pct
    FROM capacidade_por_tipo AS cpt
    LEFT JOIN noites_por_tipo as npt --LEFT JOIN porque pode não haver noites ocupadas
        ON cpt.id_tipo_quarto = npt.id_tipo_quarto
    CROSS JOIN periodo as p
    ORDER BY taxa_ocupacao_pct DESC NULLS LAST, cpt.tipo_quarto;

-- =========================================================================
-- Q06 | Reservas pendentes de pagamento com check-in hoje (Tiago)
-- Regras: data_checkin = CURRENT_DATE; estado_reserva <> 'cancelada';
--         pelo menos um pagamento com estado_pagamento = 'pendente'.
-- SQL: JOIN + EXISTS + ordenação
-- =========================================================================
SELECT r.id_reserva, c.nome, c.email, c.telemovel, r.data_checkin, r.data_checkout, r.estado_reserva
FROM reserva as r
JOIN cliente AS c -- JOIN, porque todas as reservas tem um cliente associado
    ON r.id_cliente = c.id_cliente
WHERE r.data_checkin = CURRENT_DATE
AND r.estado_reserva IN ('pendente', 'confirmada')
AND EXISTS( -- para não duplicar a reserva caso hajam várias prestações pendentes
    SELECT 1 from pagamento AS p
    WHERE p.id_reserva = r.id_reserva
    AND p.estado_pagamento = 'pendente'
)
ORDER BY r.id_reserva;


-- =========================================================================
-- Q07 | Hotel com maior receita total no último mês (Tiago)
-- Regras: alojamento (preco_noite * noites) + serviços (qtd * preco_aplicado);
--         ignora 'cancelada'; agrega em separado para não duplicar valores.
-- SQL: CTEs (WITH) + subconsulta / LIMIT 1
-- =========================================================================
WITH periodo AS ( -- Cria uma tabela auxiliar periodo para descobrirmos a taxa de ocupação
    SELECT -- intervalo de análise (julho inteiro = 31 noites; data_fim exclusiva)
        DATE '2026-07-01' AS data_inicio,
        DATE '2026-08-01' AS data_fim
), receita_alojamento AS (
    SELECT q.id_hotel,
        SUM(
            tq.preco_noite * (
                LEAST(r.data_checkout, p.data_fim) - GREATEST(r.data_checkin, p.data_inicio)
            )
        ) AS total_alojamento
    FROM reserva AS r
    JOIN reserva_quarto AS rq
        ON r.id_reserva = rq.id_reserva
    JOIN quarto AS q
        ON rq.id_quarto = q.id_quarto
    JOIN tipo_quarto AS tq
        ON q.id_tipo_quarto = tq.id_tipo_quarto
    CROSS JOIN periodo AS p --CROSS JOIN, porque o periodo só tem 1 linha e este trás as 2 datas sem duplicar
    WHERE r.estado_reserva IN ('pendente', 'confirmada', 'concluida')
      AND r.data_checkin < p.data_fim
      AND r.data_checkout > p.data_inicio
    GROUP BY q.id_hotel
), receita_servicos AS (
    SELECT rh.id_hotel,
    SUM(
        rs.quantidade * rs.preco_aplicado
    ) AS total_servicos
    FROM reserva_servico AS rs
    JOIN reserva AS r
        ON rs.id_reserva = r.id_reserva
    JOIN (
        SELECT DISTINCT --1 linha por reserva/hotel para evitar duplicação de serviços
        rq.id_reserva, q.id_hotel
        FROM reserva_quarto AS rq
        JOIN quarto AS q
            ON rq.id_quarto = q.id_quarto
    ) AS rh
    ON r.id_reserva = rh.id_reserva
    CROSS JOIN periodo AS p
    WHERE r.estado_reserva IN ('pendente', 'confirmada', 'concluida')
      AND r.data_checkin < p.data_fim
      AND r.data_checkout > p.data_inicio
    GROUP BY rh.id_hotel
) SELECT h.id_hotel, h.nome_hotel,
    COALESCE(ra.total_alojamento, 0) AS total_alojamento,
    COALESCE(rs.total_servicos, 0) AS total_servicos,
    COALESCE(ra.total_alojamento, 0) + COALESCE(rs.total_servicos, 0) AS receita_total
    FROM hotel AS h
    LEFT JOIN receita_alojamento AS ra --LEFT JOIN para manter os  hotéis que tiverem só alojamento ou só serviços ou que não tenham nada
        ON h.id_hotel = ra.id_hotel
    LEFT JOIN receita_servicos AS rs
        ON h.id_hotel = rs.id_hotel
    ORDER BY receita_total DESC, h.nome_hotel --DESC  para impedir que devolvesse o pior hotel
    LIMIT 1;

-- =========================================================================
-- Q08 | Auditoria: reservas 'concluida' com valor pago != total (Tiago)
-- Regras: compara soma de pagamentos 'pago' com (alojamento + serviços)
--         e lista apenas as divergências.
-- SQL: CTEs (WITH) + LEFT JOIN (5 tabelas)
-- =========================================================================
WITH alojamento_por_reserva AS (
    SELECT r.id_reserva,
    SUM(tq.preco_noite * (r.data_checkout - r.data_checkin)) AS total_alojamento
    FROM reserva as r
    JOIN reserva_quarto AS rq
        ON r.id_reserva = rq.id_reserva
    JOIN quarto AS q
        ON rq.id_quarto = q.id_quarto
    JOIN tipo_quarto AS tq
        ON q.id_tipo_quarto = tq.id_tipo_quarto
    WHERE r.estado_reserva = 'concluida'
    GROUP BY r.id_reserva
), servico_aplicado AS(
    SELECT rs.id_reserva,
    SUM(rs.quantidade * rs.preco_aplicado) AS total_servicos
    FROM reserva_servico AS rs
    GROUP BY rs.id_reserva
), pago_por_reserva AS (
    SELECT 
        p.id_reserva, 
        SUM(p.valor_prestacao) AS total_pago
    FROM pagamento AS p
    Where p.estado_pagamento = 'pago'
    GROUP BY p.id_reserva
) SELECT r.id_reserva, c.nome,
    COALESCE(apr.total_alojamento, 0) AS total_alojamento,
    COALESCE(spr.total_servicos, 0) AS total_servicos,
    COALESCE(apr.total_alojamento, 0) + COALESCE(spr.total_servicos, 0) AS total_devido,
    COALESCE(ppr.total_pago, 0) AS total_pago,
    COALESCE(ppr.total_pago, 0) - (COALESCE(apr.total_alojamento, 0) + COALESCE(spr.total_servicos, 0)) AS diferenca
FROM reserva AS r
JOIN cliente AS c
    ON r.id_cliente = c.id_cliente
LEFT JOIN alojamento_por_reserva AS apr --LEFT JOIN nas 3 porque pode haver reservas sem serviços ou pagamentos a 0
    ON r.id_reserva = apr.id_reserva
LEFT JOIN servico_aplicado AS spr
    ON r.id_reserva = spr.id_reserva
LEFT JOIN pago_por_reserva AS ppr
    ON r.id_reserva = ppr.id_reserva
WHERE r.estado_reserva = 'concluida'
  AND COALESCE(ppr.total_pago, 0) <> (COALESCE(apr.total_alojamento, 0) + COALESCE(spr.total_servicos, 0))
ORDER BY
    ABS( --ABS para evitar penalisar resultados negativos;
        COALESCE(ppr.total_pago, 0) - (COALESCE(apr.total_alojamento, 0) + COALESCE(spr.total_servicos, 0))
    ) DESC,
    r.id_reserva;

-- =========================================================================
-- Q09 | Taxa de cancelamento e receita perdida por hotel/mês (Tiago)
-- Regras: rácio de 'cancelada' sobre o total criado e valor estimado perdido;
--         filtra hotéis/meses acima de um limiar (HAVING).
-- SQL: COUNT(*) FILTER + GROUP BY + HAVING
-- =========================================================================
SELECT h.id_hotel, h.nome_hotel, DATE_TRUNC('month', r.data_checkin)::date AS mes,
    COUNT(DISTINCT r.id_reserva) AS total_reservas, --evita contar 2 vezes reservas com 2 quartos
    COUNT(DISTINCT r.id_reserva) FILTER (WHERE r.estado_reserva = 'cancelada') AS total_reservas_canceladas,
    ROUND(
        (
            COUNT(DISTINCT r.id_reserva) FILTER (WHERE r.estado_reserva = 'cancelada')
            * 100.0
        ) / NULLIF(COUNT(DISTINCT r.id_reserva), 0),
        2
    ) AS taxa_cancelamento_pct,
    COALESCE(
        SUM(tq.preco_noite * (r.data_checkout - r.data_checkin))
            FILTER (WHERE r.estado_reserva = 'cancelada'),
        0
    ) AS receita_perdida_estimada
FROM reserva AS r
JOIN reserva_quarto AS rq --JOIN porque só entram reservas com quarto, hotel e preço
    ON r.id_reserva = rq.id_reserva
JOIN quarto AS q
    ON rq.id_quarto = q.id_quarto
JOIN hotel AS h
    ON q.id_hotel = h.id_hotel
JOIN tipo_quarto AS tq
    ON q.id_tipo_quarto = tq.id_tipo_quarto
GROUP BY h.id_hotel, h.nome_hotel, mes
HAVING ( --filtra grupos já agregados
    COUNT(DISTINCT r.id_reserva) FILTER (WHERE r.estado_reserva = 'cancelada')
    * 100.0
) / NULLIF(COUNT(DISTINCT r.id_reserva), 0) > 20
ORDER BY mes, taxa_cancelamento_pct DESC, h.nome_hotel;

-- =========================================================================
-- Q10 | Clientes recorrentes com gasto acima da média (Ray | Avançada)
-- Regras: reservas 'concluida'; mínimo 2 estadias; gasto sem duplicar
--         quartos/serviços e superior à média global por cliente.
-- SQL: CTEs (WITH) + GROUP BY + HAVING + subconsulta
-- =========================================================================


-- =========================================================================
-- Q11 | Ranking de serviços mais rentáveis por hotel (Ray | Avançada)
-- Regras: receita de serviços por hotel (exclui 'cancelada') e peso na
--         receita total; mantém serviços sem movimento se aplicável.
-- SQL: Window Function (RANK/ROW_NUMBER) + LEFT JOIN
-- =========================================================================