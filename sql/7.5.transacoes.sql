-- ============================================================================
-- 7.5. Transações e Atomicidade
-- ============================================================================

-- ============================================================
-- EXPERIENCIA 1: Unidade logica completa com BEGIN ... COMMIT
-- ============================================================

-- Estado inicial
SELECT
    (SELECT COUNT(*) FROM reserva)         AS total_reservas,
    (SELECT COUNT(*) FROM reserva_quarto)  AS total_reserva_quarto,
    (SELECT COUNT(*) FROM reserva_servico) AS total_reserva_servico,
    (SELECT COUNT(*) FROM pagamento)       AS total_pagamentos;

BEGIN;

-- 1. Cria reserva pendente (datas futuras isoladas para evitar conflito)
INSERT INTO reserva (
    id_cliente, id_funcionario, estado_reserva, num_hospedes, data_checkin, data_checkout
)
VALUES (
    1,
    NULL,
    'pendente',
    1,
    DATE '2031-07-10',
    DATE '2031-07-12'
);

-- 2. Associa o quarto 1 (disponivel)
INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT id_reserva, 1
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-10';

-- 3. Associa 2 unidades do servico 1
INSERT INTO reserva_servico (id_reserva, id_servico, data_servico, quantidade, preco_aplicado)
SELECT r.id_reserva, s.id_servico, DATE '2031-07-10', 2, s.preco_unitario
FROM reserva r
JOIN servico s ON s.id_servico = 1
WHERE r.id_cliente = 1
  AND r.data_checkin = DATE '2031-07-10';

-- 4. Regista pagamento integral (2 noites * preco_noite + total dos servicos)
INSERT INTO pagamento (
    id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento,
    estado_pagamento, data_prevista, data_pagamento
)
SELECT
    r.id_reserva,
    1,
    (2 * tq.preco_noite) + COALESCE((
        SELECT SUM(rs.quantidade * rs.preco_aplicado)
        FROM reserva_servico rs
        WHERE rs.id_reserva = r.id_reserva
    ), 0),
    'mbway',
    'pago',
    CURRENT_DATE,
    CURRENT_DATE
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q          ON q.id_quarto = rq.id_quarto
JOIN tipo_quarto tq    ON tq.id_tipo_quarto = q.id_tipo_quarto
WHERE r.id_cliente = 1
  AND r.data_checkin = DATE '2031-07-10';

COMMIT;

-- Estado final
SELECT
    (SELECT COUNT(*) FROM reserva)         AS total_reservas,
    (SELECT COUNT(*) FROM reserva_quarto)  AS total_reserva_quarto,
    (SELECT COUNT(*) FROM reserva_servico) AS total_reserva_servico,
    (SELECT COUNT(*) FROM pagamento)       AS total_pagamentos;

SELECT r.id_reserva, r.estado_reserva, r.data_checkin, r.data_checkout,
       p.valor_prestacao, p.estado_pagamento
FROM reserva r
JOIN pagamento p ON p.id_reserva = r.id_reserva
WHERE r.id_cliente = 1
  AND r.data_checkin = DATE '2031-07-10';


-- ============================================================
-- EXPERIENCIA 2: Desistencia a meio da operacao (ROLLBACK)
-- ============================================================

-- Estado inicial
SELECT
    (SELECT COUNT(*) FROM reserva)        AS total_reservas,
    (SELECT COUNT(*) FROM reserva_quarto) AS total_reserva_quarto;

BEGIN;

INSERT INTO reserva (
    id_cliente, id_funcionario, estado_reserva, num_hospedes, data_checkin, data_checkout
)
VALUES (
    1,
    NULL,
    'pendente',
    1,
    DATE '2031-07-15',
    DATE '2031-07-17'
);

INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT id_reserva, 1
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-15';

SELECT id_reserva, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-15';

ROLLBACK;

-- Estado final
SELECT
    (SELECT COUNT(*) FROM reserva)        AS total_reservas,
    (SELECT COUNT(*) FROM reserva_quarto) AS total_reserva_quarto;

SELECT id_reserva, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-15';


-- ============================================================
-- EXPERIENCIA 3: Situacao de falha e atomicidade (ROLLBACK)
-- ============================================================

-- Estado inicial
SELECT
    (SELECT COUNT(*) FROM reserva)        AS total_reservas,
    (SELECT COUNT(*) FROM reserva_quarto) AS total_reserva_quarto,
    (SELECT COUNT(*) FROM pagamento)      AS total_pagamentos;

BEGIN;

-- Operacao valida: cria reserva
INSERT INTO reserva (
    id_cliente, id_funcionario, estado_reserva, num_hospedes, data_checkin, data_checkout
)
VALUES (
    1,
    NULL,
    'pendente',
    1,
    DATE '2031-07-20',
    DATE '2031-07-22'
);

-- Operacao valida: aloca quarto
INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT id_reserva, 1
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-20';

-- FALHA ESPERADA: pagamento excede o valor da estadia (trg_gerirPagamento)
INSERT INTO pagamento (
    id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento,
    estado_pagamento, data_prevista, data_pagamento
)
SELECT
    id_reserva,
    1,
    99999.99,
    'mbway',
    'pago',
    CURRENT_DATE,
    CURRENT_DATE
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-20';

-- Deve ser ignorada: transacao abortada
SELECT id_reserva
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-20';

ROLLBACK;

-- Estado final
SELECT
    (SELECT COUNT(*) FROM reserva)        AS total_reservas,
    (SELECT COUNT(*) FROM reserva_quarto) AS total_reserva_quarto,
    (SELECT COUNT(*) FROM pagamento)      AS total_pagamentos;

SELECT id_reserva, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE id_cliente = 1
  AND data_checkin = DATE '2031-07-20';