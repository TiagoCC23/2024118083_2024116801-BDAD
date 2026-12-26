-- ============================================================================
-- 7.7. Desempenho e Índices
-- ============================================================================

-- psql -U postgres -d hotel_db -P pager=off -f sql/7.7.desempenho_indices.sql

-- Garantir estado inicial limpo e reproduzível (sem o índice)
DROP INDEX IF EXISTS idx_reserva_data_checkin;
ANALYZE reserva;

--  Volume de dados e índices existentes em reserva
SELECT COUNT(*) AS total_reservas,
       MIN(data_checkin) AS min_checkin,
       MAX(data_checkin) AS max_checkin
FROM reserva;

SELECT indexname, indexdef
FROM pg_indexes
WHERE tablename = 'reserva';

--  ANTES do índice
EXPLAIN
SELECT id_reserva, id_cliente, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE data_checkin >= DATE '2026-07-01'
  AND data_checkin < DATE '2026-07-08';

EXPLAIN ANALYZE
SELECT id_reserva, id_cliente, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE data_checkin >= DATE '2026-07-01'
  AND data_checkin < DATE '2026-07-08';

--  Criar índice B-tree em data_checkin e atualizar estatísticas
CREATE INDEX idx_reserva_data_checkin ON reserva (data_checkin);
ANALYZE reserva;

--  DEPOIS do índice
EXPLAIN
SELECT id_reserva, id_cliente, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE data_checkin >= DATE '2026-07-01'
  AND data_checkin < DATE '2026-07-08';

EXPLAIN ANALYZE
SELECT id_reserva, id_cliente, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE data_checkin >= DATE '2026-07-01'
  AND data_checkin < DATE '2026-07-08';