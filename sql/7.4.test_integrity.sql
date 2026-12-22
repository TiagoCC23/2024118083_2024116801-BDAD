-- =============================================================================
-- 7.4. Testes de Integridade Declarativa e Triggers
-- Executa tudo dentro de BEGIN ... ROLLBACK para preservar o estado de seed.sql
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- TI01: Dados válidos (cliente + reserva + quarto + serviço + pagamento)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_id_cliente  INTEGER;
    v_id_quarto   INTEGER;
    v_id_servico  INTEGER;
    v_id_reserva  INTEGER;
BEGIN
    INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
    VALUES ('Cliente Teste TI01', '999000111', 'CC999000111', 'ti01@teste.pt', '910000111', 'Portugal')
    RETURNING id_cliente INTO v_id_cliente;

    SELECT id_quarto INTO v_id_quarto
    FROM quarto
    WHERE id_hotel = 1 AND num_quarto = '101';

    SELECT id_servico INTO v_id_servico
    FROM servico
    ORDER BY id_servico
    LIMIT 1;

    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_id_cliente, NULL, CURRENT_DATE, DATE '2027-06-10', DATE '2027-06-12', 'pendente', 1)
    RETURNING id_reserva INTO v_id_reserva;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_id_reserva, v_id_quarto);

    INSERT INTO reserva_servico (id_reserva, id_servico, data_servico, quantidade, preco_aplicado)
    VALUES (v_id_reserva, v_id_servico, DATE '2027-06-10', 1, 15.00);

    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_id_reserva, 1, 50.00, 'mbway', 'pendente', DATE '2027-06-09', NULL);

    RAISE NOTICE '[TI01] PASSOU - Dados válidos inseridos (id_reserva=%).', v_id_reserva;
END $$;

-- -----------------------------------------------------------------------------
-- TI02: RN08 positivo - gestor_cadeia com id_hotel NULL
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO funcionario (id_hotel, nome, nif, email, telemovel, cargo, data_contratacao)
    VALUES (NULL, 'Gestor Teste TI02', '999000222', 'ti02@teste.pt', '910000222', 'gestor_cadeia', CURRENT_DATE);
    RAISE NOTICE '[TI02] PASSOU - gestor_cadeia sem hotel aceite.';
END $$;

-- -----------------------------------------------------------------------------
-- TI03: PK duplicada em reserva_quarto
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_r INTEGER;
    v_q INTEGER;
BEGIN
    SELECT id_reserva, id_quarto INTO v_r, v_q FROM reserva_quarto LIMIT 1;
    INSERT INTO reserva_quarto (id_reserva, id_quarto) VALUES (v_r, v_q);
    RAISE NOTICE '[TI03] FALHOU - PK duplicada foi aceite!';
EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE '[TI03] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI04: RN05 - NIF duplicado em cliente
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
    VALUES ('Duplicado NIF', '245678901', 'CC999000444', 'ti04@teste.pt', '910000444', 'Portugal');
    RAISE NOTICE '[TI04] FALHOU - NIF duplicado foi aceite!';
EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE '[TI04] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI05: RN05 - doc_identificacao duplicado em cliente
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_doc VARCHAR;
BEGIN
    SELECT doc_identificacao INTO v_doc FROM cliente WHERE nif = '245678901';
    INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
    VALUES ('Duplicado Doc', '999000555', v_doc, 'ti05@teste.pt', '910000555', 'Portugal');
    RAISE NOTICE '[TI05] FALHOU - Documento duplicado foi aceite!';
EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE '[TI05] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI06: UNIQUE composto (id_hotel, num_quarto)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_tipo INTEGER;
BEGIN
    SELECT id_tipoquarto INTO v_tipo FROM tipo_quarto LIMIT 1;
    INSERT INTO quarto (id_hotel, id_tipoquarto, num_quarto, piso, estado_manutencao)
    VALUES (1, v_tipo, '101', 1, 'livre_limpo');
    RAISE NOTICE '[TI06] FALHOU - Quarto 101 duplicado no mesmo hotel foi aceite!';
EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE '[TI06] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI07: RN01 - FK inexistente (id_cliente = 999999)
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (999999, NULL, CURRENT_DATE, DATE '2027-07-01', DATE '2027-07-03', 'pendente', 1);
    RAISE NOTICE '[TI07] FALHOU - FK inexistente foi aceite!';
EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE '[TI07] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI08: ON DELETE RESTRICT - apagar cliente com reservas
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    DELETE FROM cliente WHERE nif = '245678901';
    RAISE NOTICE '[TI08] FALHOU - Cliente com reservas foi eliminado!';
EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE '[TI08] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI09: RN01 - NULL não permitido em reserva.id_cliente
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (NULL, NULL, CURRENT_DATE, DATE '2027-07-01', DATE '2027-07-03', 'pendente', 1);
    RAISE NOTICE '[TI09] FALHOU - id_cliente NULL foi aceite!';
EXCEPTION WHEN not_null_violation THEN
    RAISE NOTICE '[TI09] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI10: NULL não permitido em cliente.nif
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO cliente (nome, nif, doc_identificacao, email, telemovel, pais)
    VALUES ('Cliente Sem NIF', NULL, 'CC999001010', 'ti10@teste.pt', '910001010', 'Portugal');
    RAISE NOTICE '[TI10] FALHOU - NIF NULL foi aceite!';
EXCEPTION WHEN not_null_violation THEN
    RAISE NOTICE '[TI10] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI11: RN02 - CHECK data_checkout > data_checkin
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli INTEGER;
BEGIN
    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;
    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, DATE '2027-07-05', DATE '2027-07-05', 'pendente', 1);
    RAISE NOTICE '[TI11] FALHOU - Check-out igual ao check-in foi aceite!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '[TI11] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI12: RN06 - CHECK valor_prestacao inválido (-50.00)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_res INTEGER;
BEGIN
    SELECT id_reserva INTO v_res FROM reserva WHERE estado_reserva <> 'cancelada' LIMIT 1;
    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_res, 99, -50.00, 'mbway', 'pendente', CURRENT_DATE, NULL);
    RAISE NOTICE '[TI12] FALHOU - valor_prestacao negativo foi aceite!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '[TI12] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI13: RN07 / Domínio - metodo_pagamento inválido
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_res INTEGER;
BEGIN
    SELECT id_reserva INTO v_res FROM reserva WHERE estado_reserva <> 'cancelada' LIMIT 1;
    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_res, 98, 25.00, 'criptomoeda', 'pendente', CURRENT_DATE, NULL);
    RAISE NOTICE '[TI13] FALHOU - metodo_pagamento inválido foi aceite!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '[TI13] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI14: RN08 - gestor_cadeia com id_hotel NOT NULL
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO funcionario (id_hotel, nome, nif, email, telemovel, cargo, data_contratacao)
    VALUES (1, 'Gestor Inválido', '999001414', 'ti14@teste.pt', '910001414', 'gestor_cadeia', CURRENT_DATE);
    RAISE NOTICE '[TI14] FALHOU - gestor_cadeia com hotel foi aceite!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '[TI14] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI15: RN08 - rececionista com id_hotel NULL
-- -----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO funcionario (id_hotel, nome, nif, email, telemovel, cargo, data_contratacao)
    VALUES (NULL, 'Rececionista Inválido', '999001515', 'ti15@teste.pt', '910001515', 'rececionista', CURRENT_DATE);
    RAISE NOTICE '[TI15] FALHOU - rececionista sem hotel foi aceite!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '[TI15] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TI16: Regra condicional - pagamento 'pago' sem data_pagamento
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_res INTEGER;
BEGIN
    SELECT id_reserva INTO v_res FROM reserva WHERE estado_reserva <> 'cancelada' LIMIT 1;
    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_res, 97, 25.00, 'mbway', 'pago', CURRENT_DATE, NULL);
    RAISE NOTICE '[TI16] FALHOU - Pagamento pago sem data_pagamento foi aceite!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '[TI16] PASSOU - Rejeitado (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TT01: Trigger trg_validarReserva - overbooking (negativo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli      INTEGER;
    v_q        INTEGER;
    v_in       DATE;
    v_out      DATE;
    v_nova_res INTEGER;
BEGIN
    SELECT r.data_checkin, r.data_checkout, rq.id_quarto
      INTO v_in, v_out, v_q
    FROM reserva r
    JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
    WHERE r.estado_reserva IN ('pendente', 'confirmada')
    LIMIT 1;

    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;

    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, v_in, v_out, 'confirmada', 1)
    RETURNING id_reserva INTO v_nova_res;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_nova_res, v_q);

    RAISE NOTICE '[TT01] FALHOU - Overbooking foi aceite!';
EXCEPTION WHEN raise_exception THEN
    RAISE NOTICE '[TT01] PASSOU - Trigger bloqueou overbooking (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TT02: Trigger trg_validarReserva - reserva back-to-back (positivo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli      INTEGER;
    v_q        INTEGER;
    v_out      DATE;
    v_nova_res INTEGER;
BEGIN
    SELECT r.data_checkout, rq.id_quarto
      INTO v_out, v_q
    FROM reserva r
    JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
    WHERE r.estado_reserva IN ('pendente', 'confirmada')
    ORDER BY r.data_checkout DESC
    LIMIT 1;

    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;

    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, v_out, v_out + 2, 'pendente', 1)
    RETURNING id_reserva INTO v_nova_res;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_nova_res, v_q);

    RAISE NOTICE '[TT02] PASSOU - Reserva back-to-back aceite (check-in=%).', v_out;
END $$;

-- -----------------------------------------------------------------------------
-- TT03: Trigger trg_validarReserva - sobreposição apenas com reserva 'cancelada' (positivo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli      INTEGER;
    v_q        INTEGER;
    v_nova_res INTEGER;
BEGIN
    SELECT id_quarto INTO v_q FROM quarto WHERE id_hotel = 1 AND num_quarto = '101';
    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;

    -- Intervalo 2026-07-01..04 sobrepõe-se à R2 (cancelada) e não se sobrepõe a ativas
    -- Nota: ajusta as datas se R3 ('concluida') for incluída pelo trigger conforme RN03
    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, DATE '2026-07-01', DATE '2026-07-02', 'pendente', 1)
    RETURNING id_reserva INTO v_nova_res;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_nova_res, v_q);

    RAISE NOTICE '[TT03] PASSOU - Sobreposição apenas com cancelada aceite.';
END $$;

-- -----------------------------------------------------------------------------
-- TT04: Trigger trg_validarReserva - quarto em manutenção (negativo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli      INTEGER;
    v_q_manut  INTEGER;
    v_nova_res INTEGER;
BEGIN
    SELECT id_quarto INTO v_q_manut FROM quarto WHERE estado_manutencao = 'em_manutencao' LIMIT 1;
    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;

    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, DATE '2027-08-01', DATE '2027-08-03', 'pendente', 1)
    RETURNING id_reserva INTO v_nova_res;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_nova_res, v_q_manut);

    RAISE NOTICE '[TT04] FALHOU - Quarto em manutenção foi reservado!';
EXCEPTION WHEN raise_exception THEN
    RAISE NOTICE '[TT04] PASSOU - Trigger bloqueou quarto em manutenção (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TT05: Trigger trg_gerirPagamento - pagamento em reserva cancelada (negativo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_res_canc INTEGER;
BEGIN
    SELECT id_reserva INTO v_res_canc FROM reserva WHERE estado_reserva = 'cancelada' LIMIT 1;
    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_res_canc, 50, 10.00, 'dinheiro', 'pago', CURRENT_DATE, CURRENT_DATE);
    RAISE NOTICE '[TT05] FALHOU - Pagamento em reserva cancelada foi aceite!';
EXCEPTION WHEN raise_exception THEN
    RAISE NOTICE '[TT05] PASSOU - Trigger bloqueou pagamento em reserva cancelada (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TT06: Trigger trg_gerirPagamento - excesso de pagamento (negativo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli        INTEGER;
    v_q          INTEGER;
    v_nova_res   INTEGER;
    v_preco      NUMERIC(10,2);
BEGIN
    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;
    SELECT q.id_quarto, t.preco_noite INTO v_q, v_preco
    FROM quarto q
    JOIN tipo_quarto t ON t.id_tipoquarto = q.id_tipoquarto
    WHERE q.estado_manutencao = 'livre_limpo'
    LIMIT 1;

    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, DATE '2027-09-01', DATE '2027-09-02', 'pendente', 1)
    RETURNING id_reserva INTO v_nova_res;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_nova_res, v_q);

    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_nova_res, 1, v_preco + 10.00, 'cartao_credito', 'pago', CURRENT_DATE, CURRENT_DATE);

    RAISE NOTICE '[TT06] FALHOU - Pagamento acima do total da estadia foi aceite!';
EXCEPTION WHEN raise_exception THEN
    RAISE NOTICE '[TT06] PASSOU - Trigger bloqueou excesso de pagamento (SQLSTATE %): %', SQLSTATE, SQLERRM;
END $$;

-- -----------------------------------------------------------------------------
-- TT07: Trigger trg_gerirPagamento - confirmação automática (positivo)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_cli        INTEGER;
    v_q          INTEGER;
    v_nova_res   INTEGER;
    v_preco      NUMERIC(10,2);
    v_estado     VARCHAR;
BEGIN
    SELECT id_cliente INTO v_cli FROM cliente LIMIT 1;
    SELECT q.id_quarto, t.preco_noite INTO v_q, v_preco
    FROM quarto q
    JOIN tipo_quarto t ON t.id_tipoquarto = q.id_tipoquarto
    WHERE q.estado_manutencao = 'livre_limpo'
    LIMIT 1;

    INSERT INTO reserva (id_cliente, id_funcionario, data_criacao, data_checkin, data_checkout, estado_reserva, num_hospedes)
    VALUES (v_cli, NULL, CURRENT_DATE, DATE '2027-10-01', DATE '2027-10-02', 'pendente', 1)
    RETURNING id_reserva INTO v_nova_res;

    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (v_nova_res, v_q);

    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
    VALUES (v_nova_res, 1, v_preco, 'cartao_debito', 'pago', CURRENT_DATE, CURRENT_DATE);

    SELECT estado_reserva INTO v_estado FROM reserva WHERE id_reserva = v_nova_res;

    IF v_estado = 'confirmada' THEN
        RAISE NOTICE '[TT07] PASSOU - Estado atualizado automaticamente para confirmada.';
    ELSE
        RAISE NOTICE '[TT07] FALHOU - Estado esperado=confirmada, observado=%', v_estado;
    END IF;
END $$;

ROLLBACK;