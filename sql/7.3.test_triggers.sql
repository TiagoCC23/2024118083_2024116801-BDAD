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