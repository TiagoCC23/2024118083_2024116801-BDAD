--psql -U postgres -d hotel_db -f sql/7.1.dificult_queries.sql
\c hotel_db
\encoding UTF8

-- =========================================================================
-- Q01 | Quartos disponíveis num intervalo de datas (Tiago | Avançada)
-- Regras: data_inicio < data_fim; sem sobreposição (permite back-to-back);
--         ignora reservas 'cancelada' e quartos 'em_manutencao'.
-- SQL: Múltiplos JOIN + NOT EXISTS
-- =========================================================================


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
-- Q05 | Taxa de ocupação por tipo de quarto num período (Tiago | Avançada)
-- Regras: recorta estadias ao período (LEAST/GREATEST); ignora 'cancelada'
--         e quartos 'em_manutencao'; divide noites ocupadas pelas disponíveis.
-- SQL: CTE (WITH) + LEAST/GREATEST + GROUP BY
-- =========================================================================


-- =========================================================================
-- Q06 | Reservas pendentes de pagamento com check-in hoje (Tiago | Simples)
-- Regras: data_checkin = CURRENT_DATE; estado_reserva <> 'cancelada';
--         pelo menos um pagamento com estado_pagamento = 'pendente'.
-- SQL: JOIN + EXISTS + ordenação
-- =========================================================================


-- =========================================================================
-- Q07 | Hotel com maior receita total no último mês (Tiago | Avançada)
-- Regras: alojamento (preco_noite * noites) + serviços (qtd * preco_aplicado);
--         ignora 'cancelada'; agrega em separado para não duplicar valores.
-- SQL: CTEs (WITH) + subconsulta / LIMIT 1
-- =========================================================================


-- =========================================================================
-- Q08 | Auditoria: reservas 'concluida' com valor pago != total (Tiago | Avançada)
-- Regras: compara soma de pagamentos 'pago' com (alojamento + serviços)
--         e lista apenas as divergências.
-- SQL: CTEs (WITH) + LEFT JOIN (5 tabelas)
-- =========================================================================


-- =========================================================================
-- Q09 | Taxa de cancelamento e receita perdida por hotel/mês (Tiago | Intermédia)
-- Regras: rácio de 'cancelada' sobre o total criado e valor estimado perdido;
--         filtra hotéis/meses acima de um limiar (HAVING).
-- SQL: COUNT(*) FILTER + GROUP BY + HAVING
-- =========================================================================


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