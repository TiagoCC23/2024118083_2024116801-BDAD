-- ============================================================================
-- 7.3. Teste de Triggers
-- ============================================================================

-- psql -U postgres -d postgres -f sql/7.3.test_triggers.sql
\c hotel_db
\encoding UTF8

-- =========================================================================
-- TESTE 1: Overbooking (DEVE FALHAR com RAISE EXCEPTION)
-- =========================================================================
BEGIN;
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'confirmada', 1, '2027-05-10', '2027-05-15');
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Segunda reserva no mesmo quarto 1 com datas sobrepostas -> DISPARA ERRO
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (2, 'pendente', 1, '2027-05-12', '2027-05-18');
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);
ROLLBACK;


-- =========================================================================
-- TESTE 2: Quarto em manutenção (DEVE FALHAR com RAISE EXCEPTION)
-- =========================================================================
BEGIN;
    UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 2;

    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'pendente', 1, '2027-06-01', '2027-06-05');

    -- Tenta associar quarto 2 em manutenção -> DISPARA ERRO
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 2);
ROLLBACK;


-- =========================================================================
-- TESTE 3: Encaixe Back-to-Back (DEVE PASSAR sem erro)
-- =========================================================================
BEGIN;
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'confirmada', 1, '2027-07-01', '2027-07-05');
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Check-in no mesmo dia em que a anterior faz check-out (2027-07-05) -> ACEITE
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (2, 'confirmada', 1, '2027-07-05', '2027-07-08');
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);
ROLLBACK;


-- =========================================================================
-- TESTE 4: Excesso de pagamento (DEVE FALHAR com RAISE EXCEPTION)
-- =========================================================================
BEGIN;
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'pendente', 1, '2027-08-01', '2027-08-03'); -- 2 noites
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Tenta pagar 99999.00€ (acima do valor das 2 noites) -> DISPARA ERRO
    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1, 99999.00, 'mbway', 'pago', '2027-08-01', CURRENT_DATE);
ROLLBACK;


-- =========================================================================
-- TESTE 5: Confirmação automática ao liquidar 100% da estadia (DEVE PASSAR)
-- =========================================================================
BEGIN;
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'pendente', 1, '2027-09-01', '2027-09-03'); -- 2 noites
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Paga exatamente o valor das 2 noites do quarto 1
    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    SELECT
        currval(pg_get_serial_sequence('reserva', 'id_reserva')),
        1,
        tq.preco_noite * 2,
        'cartao_credito',
        'pago',
        '2027-09-01',
        CURRENT_DATE
    FROM quarto q
    JOIN tipo_quarto tq ON q.id_tipo_quarto = tq.id_tipo_quarto
    WHERE q.id_quarto = 1;

    -- Confirma que o trigger mudou automaticamente estado_reserva para 'confirmada'
    SELECT id_reserva, estado_reserva AS estado_apos_pagamento
    FROM reserva
    WHERE id_reserva = currval(pg_get_serial_sequence('reserva', 'id_reserva'));
ROLLBACK;


-- =========================================================================
-- TESTE 6: Capacidade insuficiente — RN04 (DEVE FALHAR com RAISE EXCEPTION)
-- =========================================================================
BEGIN;
    -- Tenta reservar o quarto 1 com capacidade_maxima + 1 hóspedes
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    SELECT 1, 'pendente', tq.capacidade_maxima + 1, '2027-10-01', '2027-10-03'
    FROM quarto q
    JOIN tipo_quarto tq ON q.id_tipo_quarto = tq.id_tipo_quarto
    WHERE q.id_quarto = 1;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Força validação do CONSTRAINT TRIGGER deferred antes do ROLLBACK -> DISPARA ERRO
    SET CONSTRAINTS ALL IMMEDIATE;
ROLLBACK;


-- =========================================================================
-- TESTE 7: Múltiplos quartos com capacidade combinada — RN04 (DEVE PASSAR)
-- =========================================================================
BEGIN;
    CREATE TEMP TABLE tmp_dois_quartos ON COMMIT DROP AS
    SELECT q1.id_quarto AS q1_id, q2.id_quarto AS q2_id,
           (tq1.capacidade_maxima + tq2.capacidade_maxima) AS cap_total
    FROM quarto q1
    JOIN tipo_quarto tq1 ON q1.id_tipo_quarto = tq1.id_tipo_quarto
    JOIN quarto q2 ON q2.id_hotel = q1.id_hotel AND q2.id_quarto <> q1.id_quarto
    JOIN tipo_quarto tq2 ON q2.id_tipo_quarto = tq2.id_tipo_quarto
    WHERE q1.id_quarto = 1
      AND q2.estado_manutencao <> 'em_manutencao'
    LIMIT 1;

    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    SELECT 1, 'pendente', cap_total, '2027-10-10', '2027-10-12'
    FROM tmp_dois_quartos;

    -- 1.º quarto isolado ainda tem capacidade < cap_total (adiado pelo DEFERRABLE)
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    SELECT currval(pg_get_serial_sequence('reserva', 'id_reserva')), q1_id FROM tmp_dois_quartos;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    SELECT currval(pg_get_serial_sequence('reserva', 'id_reserva')), q2_id FROM tmp_dois_quartos;

    -- Valida soma das capacidades -> ACEITE
    SET CONSTRAINTS ALL IMMEDIATE;
ROLLBACK;


-- =========================================================================
-- TESTE 8: Quartos de hotéis diferentes (DEVE FALHAR com RAISE EXCEPTION)
-- =========================================================================
BEGIN;
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'pendente', 1, '2027-11-01', '2027-11-03');

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Tenta associar um quarto de outro hotel à mesma reserva -> DISPARA ERRO
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    SELECT currval(pg_get_serial_sequence('reserva', 'id_reserva')), q2.id_quarto
    FROM quarto q1
    JOIN quarto q2 ON q2.id_hotel <> q1.id_hotel
    WHERE q1.id_quarto = 1
      AND q2.estado_manutencao <> 'em_manutencao'
    LIMIT 1;
ROLLBACK;


-- =========================================================================
-- TESTE 9: Serviço indisponível no hotel (DEVE FALHAR com RAISE EXCEPTION)
-- =========================================================================
BEGIN;
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'pendente', 1, '2027-11-10', '2027-11-12');
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1);

    -- Remove temporariamente 1 serviço do hotel do quarto 1 para simular indisponibilidade
    CREATE TEMP TABLE tmp_srv_indisponivel ON COMMIT DROP AS
    SELECT hs.id_servico
    FROM hotel_servico hs
    JOIN quarto q ON hs.id_hotel = q.id_hotel
    WHERE q.id_quarto = 1
    LIMIT 1;

    DELETE FROM hotel_servico hs
    USING quarto q, tmp_srv_indisponivel t
    WHERE q.id_quarto = 1
      AND hs.id_hotel = q.id_hotel
      AND hs.id_servico = t.id_servico;

    -- Tenta associar esse serviço indisponível ao hotel -> DISPARA ERRO
    INSERT INTO reserva_servico (id_reserva, id_servico, quantidade, preco_aplicado)
    SELECT currval(pg_get_serial_sequence('reserva', 'id_reserva')),
           t.id_servico, 1, 15.00
    FROM tmp_srv_indisponivel t;
ROLLBACK;