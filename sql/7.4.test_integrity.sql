-- ============================================================================
-- 7.4. Teste de Integridade
-- ============================================================================

-- psql -U postgres -d hotel_db -P pager=off -f sql/7.4.test_integrity.sql

----------------
-- INTEGRIDADE
----------------

-- TI01 [POSITIVO]: Dados válidos (cliente + reserva)
BEGIN;
INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
VALUES ('Cliente Teste TI01', '999000111', 'CC999000111', 'ti01@teste.pt', '910000111', 'Portugal');

INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES ((SELECT MAX(id_cliente) FROM cliente), NULL, CURRENT_DATE, DATE '2029-06-10', DATE '2029-06-12', 'pendente', 1);
ROLLBACK;

-- TI02 [POSITIVO]: RN08 - gestor_cadeia com id_hotel NULL
BEGIN;
INSERT INTO funcionario (id_hotel, nome, nif, email, telemovel, cargo, data_contratacao)
VALUES (NULL, 'Gestor Teste TI02', '999000222', 'ti02@teste.pt', '910000222', 'gestor_cadeia', CURRENT_DATE);
ROLLBACK;

-- TI03 [NEGATIVO]: PK duplicada em reserva_quarto
BEGIN;
INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT id_reserva, id_quarto
FROM reserva_quarto
ORDER BY id_reserva, id_quarto
LIMIT 1;
ROLLBACK;

-- TI04 [NEGATIVO]: RN05 - NIF duplicado em cliente
BEGIN;
INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
VALUES ('Duplicado NIF', (SELECT nif FROM cliente ORDER BY id_cliente LIMIT 1), 'CC999000444', 'ti04@teste.pt', '910000444', 'Portugal');
ROLLBACK;

-- TI05 [NEGATIVO]: RN05 - doc_identificacao duplicado em cliente
BEGIN;
INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
VALUES ('Duplicado Doc', '999000555', (SELECT doc_identificacao FROM cliente ORDER BY id_cliente LIMIT 1), 'ti05@teste.pt', '910000555', 'Portugal');
ROLLBACK;

-- TI06 [NEGATIVO]: D1 - UNIQUE composto (id_hotel, num_quarto)
BEGIN;
INSERT INTO quarto (id_hotel, id_tipo_quarto, num_quarto, piso, estado_manutencao)
VALUES (1, (SELECT id_tipo_quarto FROM tipo_quarto ORDER BY id_tipo_quarto LIMIT 1), '101', 1, 'livre_limpo');
ROLLBACK;

-- TI07 [NEGATIVO]: RN01 - FK inexistente (id_cliente = 999999)
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES (999999, NULL, CURRENT_DATE, DATE '2029-07-01', DATE '2029-07-03', 'pendente', 1);
ROLLBACK;

-- TI08 [NEGATIVO]: ON DELETE RESTRICT - apagar cliente com reservas
BEGIN;
DELETE FROM cliente
WHERE id_cliente = (SELECT id_cliente FROM reserva ORDER BY id_reserva LIMIT 1);
ROLLBACK;

-- TI09 [NEGATIVO]: RN01 - NULL não permitido em reserva.id_cliente
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES (NULL, NULL, CURRENT_DATE, DATE '2029-07-01', DATE '2029-07-03', 'pendente', 1);
ROLLBACK;

-- TI10 [NEGATIVO]: NULL não permitido em cliente.nif
BEGIN;
INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
VALUES ('Cliente Sem NIF', NULL, 'CC999001010', 'ti10@teste.pt', '910001010', 'Portugal');
ROLLBACK;

-- TI11 [NEGATIVO]: RN02 - CHECK data_checkout > data_checkin
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES ((SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1), NULL, CURRENT_DATE, DATE '2029-07-05', DATE '2029-07-05', 'pendente', 1);
ROLLBACK;

-- TI12 [NEGATIVO]: RN06 - CHECK valor_prestacao negativo
BEGIN;
INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
VALUES ((SELECT id_reserva FROM reserva WHERE estado_reserva <> 'cancelada' ORDER BY id_reserva LIMIT 1), 99, -50.00, 'mbway', 'pendente', CURRENT_DATE, NULL);
ROLLBACK;

-- TI13 [NEGATIVO]: RN07 - metodo_pagamento inválido
BEGIN;
INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
VALUES ((SELECT id_reserva FROM reserva WHERE estado_reserva <> 'cancelada' ORDER BY id_reserva LIMIT 1), 98, 25.00, 'criptomoeda', 'pendente', CURRENT_DATE, NULL);
ROLLBACK;

-- TI14 [NEGATIVO]: RN08 - gestor_cadeia com id_hotel NOT NULL
BEGIN;
INSERT INTO funcionario (id_hotel, nome, nif, email, telemovel, cargo, data_contratacao)
VALUES (1, 'Gestor Inválido', '999001414', 'ti14@teste.pt', '910001414', 'gestor_cadeia', CURRENT_DATE);
ROLLBACK;

-- TI15 [NEGATIVO]: RN08 - rececionista com id_hotel NULL
BEGIN;
INSERT INTO funcionario (id_hotel, nome, nif, email, telemovel, cargo, data_contratacao)
VALUES (NULL, 'Rececionista Inválido', '999001515', 'ti15@teste.pt', '910001515', 'rececionista', CURRENT_DATE);
ROLLBACK;

-- TI16 [NEGATIVO]: Pagamento 'pago' sem data_pagamento
BEGIN;
INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
VALUES ((SELECT id_reserva FROM reserva WHERE estado_reserva <> 'cancelada' ORDER BY id_reserva LIMIT 1), 97, 25.00, 'mbway', 'pago', CURRENT_DATE, NULL);
ROLLBACK;

---------------
-- TRIGGERS
---------------

-- TT01 [NEGATIVO]: trg_validarReserva - overbooking
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
SELECT (SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1),
       NULL, CURRENT_DATE, r.data_checkin, r.data_checkout, 'confirmada', 1
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q ON q.id_quarto = rq.id_quarto
WHERE r.estado_reserva IN ('pendente', 'confirmada')
  AND q.estado_manutencao <> 'em_manutencao'
ORDER BY r.id_reserva, rq.id_quarto
LIMIT 1;

INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT (SELECT MAX(id_reserva) FROM reserva), rq.id_quarto
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q ON q.id_quarto = rq.id_quarto
WHERE r.estado_reserva IN ('pendente', 'confirmada')
  AND q.estado_manutencao <> 'em_manutencao'
ORDER BY r.id_reserva, rq.id_quarto
LIMIT 1;
ROLLBACK;

-- TT02 [POSITIVO]: trg_validarReserva - reserva back-to-back
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
SELECT (SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1),
       NULL, CURRENT_DATE, r.data_checkout, r.data_checkout + 2, 'pendente', 1
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q ON q.id_quarto = rq.id_quarto
WHERE r.estado_reserva IN ('pendente', 'confirmada')
  AND q.estado_manutencao <> 'em_manutencao'
ORDER BY r.data_checkout DESC, r.id_reserva DESC, rq.id_quarto
LIMIT 1;

INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT (SELECT MAX(id_reserva) FROM reserva), rq.id_quarto
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q ON q.id_quarto = rq.id_quarto
WHERE r.estado_reserva IN ('pendente', 'confirmada')
  AND q.estado_manutencao <> 'em_manutencao'
ORDER BY r.data_checkout DESC, r.id_reserva DESC, rq.id_quarto
LIMIT 1;
ROLLBACK;

-- TT03 [POSITIVO]: trg_validarReserva - sobreposição apenas com 'cancelada'
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
SELECT (SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1),
       NULL, CURRENT_DATE, r.data_checkin, r.data_checkout, 'pendente', 1
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q ON q.id_quarto = rq.id_quarto
WHERE r.estado_reserva = 'cancelada'
  AND q.estado_manutencao <> 'em_manutencao'
  AND NOT EXISTS (
      SELECT 1
      FROM reserva_quarto rq2
      JOIN reserva r2 ON r2.id_reserva = rq2.id_reserva
      WHERE rq2.id_quarto = rq.id_quarto
        AND r2.estado_reserva IN ('pendente', 'confirmada', 'concluida')
        AND r2.data_checkin < r.data_checkout
        AND r2.data_checkout > r.data_checkin
  )
ORDER BY r.id_reserva, rq.id_quarto
LIMIT 1;

INSERT INTO reserva_quarto (id_reserva, id_quarto)
SELECT (SELECT MAX(id_reserva) FROM reserva), rq.id_quarto
FROM reserva r
JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
JOIN quarto q ON q.id_quarto = rq.id_quarto
WHERE r.estado_reserva = 'cancelada'
  AND q.estado_manutencao <> 'em_manutencao'
  AND NOT EXISTS (
      SELECT 1
      FROM reserva_quarto rq2
      JOIN reserva r2 ON r2.id_reserva = rq2.id_reserva
      WHERE rq2.id_quarto = rq.id_quarto
        AND r2.estado_reserva IN ('pendente', 'confirmada', 'concluida')
        AND r2.data_checkin < r.data_checkout
        AND r2.data_checkout > r.data_checkin
  )
ORDER BY r.id_reserva, rq.id_quarto
LIMIT 1;
ROLLBACK;

-- TT04 [NEGATIVO]: trg_validarReserva - quarto em manutenção
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES ((SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1), NULL, CURRENT_DATE, DATE '2029-08-01', DATE '2029-08-03', 'pendente', 1);

INSERT INTO reserva_quarto (id_reserva, id_quarto)
VALUES ((SELECT MAX(id_reserva) FROM reserva), (SELECT id_quarto FROM quarto WHERE estado_manutencao = 'em_manutencao' ORDER BY id_quarto LIMIT 1));
ROLLBACK;

-- TT05 [NEGATIVO]: trg_gerirPagamento - pagamento em reserva cancelada
BEGIN;
INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
VALUES ((SELECT id_reserva FROM reserva WHERE estado_reserva = 'cancelada' ORDER BY id_reserva LIMIT 1), 50, 10.00, 'dinheiro', 'pago', CURRENT_DATE, CURRENT_DATE);
ROLLBACK;

-- TT06 [NEGATIVO]: trg_gerirPagamento - excesso de pagamento
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES ((SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1), NULL, CURRENT_DATE, DATE '2029-09-01', DATE '2029-09-02', 'pendente', 1);

INSERT INTO reserva_quarto (id_reserva, id_quarto)
VALUES ((SELECT MAX(id_reserva) FROM reserva), (SELECT id_quarto FROM quarto WHERE estado_manutencao = 'livre_limpo' ORDER BY id_quarto LIMIT 1));

INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
VALUES ((SELECT MAX(id_reserva) FROM reserva), 1, 99999.99, 'cartao_credito', 'pago', CURRENT_DATE, CURRENT_DATE);
ROLLBACK;

-- TT07 [POSITIVO]: trg_gerirPagamento - confirmação automática (1 noite paga)
BEGIN;
INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
VALUES ((SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 1), NULL, CURRENT_DATE, DATE '2029-10-01', DATE '2029-10-02', 'pendente', 1);

INSERT INTO reserva_quarto (id_reserva, id_quarto)
VALUES ((SELECT MAX(id_reserva) FROM reserva), (SELECT id_quarto FROM quarto WHERE estado_manutencao = 'livre_limpo' ORDER BY id_quarto LIMIT 1));

INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
VALUES (
    (SELECT MAX(id_reserva) FROM reserva),
    1,
    (SELECT t.preco_noite
     FROM quarto q
     JOIN tipo_quarto t ON t.id_tipo_quarto = q.id_tipo_quarto
     WHERE q.estado_manutencao = 'livre_limpo'
     ORDER BY q.id_quarto
     LIMIT 1),
    'cartao_debito',
    'pago',
    CURRENT_DATE,
    CURRENT_DATE
);

-- Deve devolver 'confirmada'
SELECT id_reserva, estado_reserva
FROM reserva
WHERE id_reserva = (SELECT MAX(id_reserva) FROM reserva);
ROLLBACK;