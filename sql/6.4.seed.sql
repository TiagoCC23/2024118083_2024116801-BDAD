-- ============================================================================
-- 6.4. Seed
-- ============================================================================

--psql -U postgres -d hotel_db -f sql/6.4.seed.sql
\encoding UTF8

-- ============================================================================
-- Povoamento massivo alinhado com schema.sql (hotel_db)
-- Gera > 50 000 reservas (~250 000+ linhas no total)
-- ============================================================================

BEGIN;

TRUNCATE TABLE
    pagamento,
    reserva_servico,
    reserva_quarto,
    reserva,
    hotel_servico,
    quarto,
    funcionario,
    cliente,
    servico,
    tipo_quarto,
    hotel
RESTART IDENTITY CASCADE;

-- 1. HOTEL (15 registos)
INSERT INTO hotel (nome_hotel, morada, cidade, pais, telemovel) VALUES
    ('Hotel UFP Porto',      'Av. da Boavista, 120',       'Porto',     'Portugal',    '+351220100001'),
    ('Hotel UFP Lisboa',     'Av. da Liberdade, 245',      'Lisboa',    'Portugal',    '+351210100002'),
    ('Hotel UFP Algarve',    'Av. Sá Carneiro, 88',        'Albufeira', 'Portugal',    '+351289100003'),
    ('Hotel UFP Coimbra',    'Rua Ferreira Borges, 45',    'Coimbra',   'Portugal',    '+351239100004'),
    ('Hotel UFP Braga',      'Av. Central, 110',           'Braga',     'Portugal',    '+351253100005'),
    ('Hotel UFP Funchal',    'Estrada Monumental, 310',    'Funchal',   'Portugal',    '+351291100006'),
    ('Hotel UFP Aveiro',     'Rua Clube dos Galitos, 18',  'Aveiro',    'Portugal',    '+351234100007'),
    ('Hotel UFP Évora',      'Praça do Giraldo, 32',       'Évora',     'Portugal',    '+351266100008'),
    ('Hotel UFP Guimarães',  'Largo do Toural, 14',        'Guimarães', 'Portugal',    '+351253100009'),
    ('Hotel UFP Viseu',      'Av. Emídio Navarro, 70',     'Viseu',     'Portugal',    '+351232100010'),
    ('Hotel UFP Faro',       'Rua de Santo António, 55',   'Faro',      'Portugal',    '+351289100011'),
    ('Hotel UFP Madrid',     'Gran Vía, 64',               'Madrid',    'Espanha',     '+34910100012'),
    ('Hotel UFP Sevilha',    'Av. de la Constitución, 22', 'Sevilha',   'Espanha',     '+34954100013'),
    ('Hotel UFP Paris',      'Rue de Rivoli, 102',         'Paris',     'França',      '+33140100014'),
    ('Hotel UFP Londres',    'Kensington High St, 85',     'Londres',   'Reino Unido', '+44207100015');

-- 2. TIPO_QUARTO (6 registos)
INSERT INTO tipo_quarto (nome_tipo, descricao, capacidade_maxima, preco_noite) VALUES
    ('Individual Standard', 'Quarto funcional para 1 hóspede com secretária e Wi-Fi.',     1,  65.00),
    ('Duplo Standard',      'Quarto confortável com cama de casal e vista cidade.',        2,  95.00),
    ('Twin Executivo',      'Duas camas individuais, área de trabalho e máquina de café.', 2, 115.00),
    ('Duplo Superior',      'Quarto amplo com varanda e cama extra opcional.',             3, 140.00),
    ('Suite Júnior',        'Área de estar separada e amenities premium.',                 3, 180.00),
    ('Suite Familiar',      'Dois ambientes comunicantes ideais para famílias.',           4, 230.00);

-- 3. SERVICO (12 registos) — 'Late Check-out' fica sem consumos (Q04)
INSERT INTO servico (nome_servico, preco_unitario) VALUES
    ('Pequeno-Almoço Buffet', 15.00),
    ('Acesso Spa',            25.00),
    ('Estacionamento Privado',12.00),
    ('Transfer Aeroporto',    35.00),
    ('Late Check-out',        30.00),
    ('Serviço de Lavandaria', 18.00),
    ('Jantar Menu Chef',      45.00),
    ('Aluguer de Bicicleta',  14.00),
    ('Massagem Relaxante',    60.00),
    ('Cama Extra',            28.00),
    ('Room Service 24h',      20.00),
    ('Pet Friendly Kit',      16.00);

-- 4. QUARTO (15 hotéis x 20 quartos = 300 registos; num_quarto '101' repete-se nos hotéis)
INSERT INTO quarto (id_hotel, id_tipo_quarto, num_quarto, piso, estado_manutencao)
SELECT
    h.id_hotel,
    t.tq_ids[1 + ((h.id_hotel + n) % array_length(t.tq_ids, 1))],
    ((n - 1) / 4)::TEXT || LPAD((((n - 1) % 4) + 1)::TEXT, 2, '0'),
    ((n - 1) / 4)::SMALLINT,
    CASE
        WHEN (h.id_hotel * 20 + n) % 20 = 0 THEN 'em_manutencao'
        WHEN (h.id_hotel * 20 + n) % 10 = 0 THEN 'em_limpeza'
        ELSE 'livre_limpo'
    END
FROM hotel h
CROSS JOIN generate_series(1, 20) AS n
CROSS JOIN (
    SELECT ARRAY_AGG(id_tipo_quarto ORDER BY id_tipo_quarto) AS tq_ids
    FROM tipo_quarto
) t;

-- 5. HOTEL_SERVICO (~145 registos)
INSERT INTO hotel_servico (id_hotel, id_servico)
SELECT h.id_hotel, s.id_servico
FROM hotel h
CROSS JOIN servico s
WHERE s.nome_servico = 'Pequeno-Almoço Buffet'
   OR ((h.id_hotel + s.id_servico) % 5 <> 0);

-- 6. CLIENTE (5 000 registos; NIF alfanumérico ^[A-Za-z0-9]+$; cliente #5000 sem reservas para Q02)
INSERT INTO cliente (nome, pais, doc_identificacao, nif, email, telemovel)
SELECT
    (ARRAY['Ana','João','Maria','Pedro','Sofia','Tiago','Inês','Miguel','Beatriz','Diogo',
           'Carla','Rui','Helena','Gonçalo','Marta','Lucas','Claire','James','Laura','Matteo'])[1 + (g % 20)]
    || ' ' ||
    (ARRAY['Ferreira','Silva','Santos','Oliveira','Costa','Pereira','Rodrigues','Martins','Almeida','Sousa',
           'Lopes','Gomes','Ribeiro','Carvalho','Mendes','Nunes','Dupont','Smith','Weber','Rossi'])[1 + ((g * 7) % 20)],
    p.pais_nome,
    'DOC' || LPAD(g::TEXT, 8, '0'),
    CASE p.pais_nome
        WHEN 'Portugal'    THEN (200000000 + g)::VARCHAR(20)
        WHEN 'Espanha'     THEN ('ES' || (200000000 + g))::VARCHAR(20)
        WHEN 'França'      THEN ('FR' || (200000000 + g))::VARCHAR(20)
        WHEN 'Reino Unido' THEN ('GB' || (200000000 + g))::VARCHAR(20)
        WHEN 'Alemanha'    THEN ('DE' || (200000000 + g))::VARCHAR(20)
        ELSE ('BR' || (200000000 + g))::VARCHAR(20)
    END,
    'cliente.' || g || '@exemplo.pt',
    '+3519' || LPAD(((10000000 + g * 17) % 90000000)::TEXT, 8, '0')
FROM generate_series(1, 5000) AS g
CROSS JOIN LATERAL (
    SELECT (ARRAY['Portugal','Portugal','Portugal','Espanha','França','Reino Unido','Alemanha','Brasil'])[1 + (g % 8)] AS pais_nome
) p;

-- 7. FUNCIONARIO (150 registos; chk_cargo_hotel garantida)
INSERT INTO funcionario (id_hotel, nome, cargo, data_contratacao, nif, email, telemovel)
SELECT
    CASE
        WHEN g <= 3 THEN NULL
        WHEN g <= 18 THEN h.h_ids[g - 3]
        ELSE h.h_ids[1 + ((g - 19) % array_length(h.h_ids, 1))]
    END,
    (ARRAY['Beatriz','André','Catarina','Vítor','Mariana','Filipe','Patrícia','Nuno','Sara','Bruno'])[1 + (g % 10)]
    || ' ' ||
    (ARRAY['Almeida','Marques','Teixeira','Pinto','Coelho','Fonseca','Moreira','Tavares','Neves','Cardoso'])[1 + ((g * 3) % 10)],
    CASE
        WHEN g <= 3 THEN 'gestor_cadeia'
        WHEN g <= 18 THEN 'gestor_hotel'
        ELSE 'rececionista'
    END,
    DATE '2018-01-15' + ((g * 17) % 2400),
    (300000000 + g)::VARCHAR(20),
    'func.' || g || '@ufphotels.pt',
    '+3519' || LPAD(((20000000 + g * 19) % 90000000)::TEXT, 8, '0')
FROM generate_series(1, 150) AS g
CROSS JOIN (
    SELECT ARRAY_AGG(id_hotel ORDER BY id_hotel) AS h_ids
    FROM hotel
) h;

-- 8. RESERVA (> 50 000), RESERVA_QUARTO, RESERVA_SERVICO e PAGAMENTO
DO $$
DECLARE
    v_today           DATE := CURRENT_DATE;
    v_start_date      DATE := CURRENT_DATE - 1400;
    v_end_date        DATE := CURRENT_DATE + 60;

    v_hotel_ids       INT[];
    v_client_ids      INT[];
    v_chain_mgr_ids   INT[];
    v_metodos         TEXT[] := ARRAY['dinheiro','cartao_credito','cartao_debito','mbway','paypal','transferencia'];

    v_room_ids        INT[];
    v_room_caps       INT[];
    v_room_precos     NUMERIC[];
    v_room_estados    TEXT[];

    v_func_ids        INT[];
    v_serv_ids        INT[];
    v_serv_precos     NUMERIC[];

    v_num_hotels      INT;
    v_num_clients     INT;
    v_num_serv        INT;
    v_num_funcs       INT;

    h_idx             INT;
    r_idx             INT;
    v_curr            DATE;
    v_limit           DATE;
    v_checkin         DATE;
    v_checkout        DATE;
    v_nights          INT;
    v_data_criacao    DATE;
    v_ts_criacao      TIMESTAMP;
    v_estado          TEXT;
    v_id_cliente      INT;
    v_id_func         INT;
    v_id_reserva      INT;
    v_cap_total       INT;
    v_num_hospedes    INT;
    v_total_aloj      NUMERIC(10,2);
    v_total_serv      NUMERIC(10,2);
    v_total_res       NUMERIC(10,2);

    v_num_add_serv    INT;
    v_s_offset        INT;
    v_s_pos           INT;
    v_qty             INT;
    v_preco_apl       NUMERIC(10,2);
    v_data_serv       DATE;

    v_num_prest       INT;
    v_val_p1          NUMERIC(10,2);
    v_val_p2          NUMERIC(10,2);
    v_est_p1          TEXT;
    v_est_p2          TEXT;
    v_met_p1          TEXT;
    v_met_p2          TEXT;
    v_dt_p1           DATE;
    v_dt_p2           DATE;

    v_today_clamped   BOOLEAN;
    v_r2              INT;
BEGIN
    SELECT ARRAY_AGG(id_hotel ORDER BY id_hotel) INTO v_hotel_ids FROM hotel;

    -- Exclui o último cliente (5000) para manter 1 cliente sem reservas (Q02)
    SELECT ARRAY_AGG(id_cliente ORDER BY id_cliente) INTO v_client_ids
    FROM (SELECT id_cliente FROM cliente ORDER BY id_cliente LIMIT 4999) c;

    SELECT ARRAY_AGG(id_funcionario ORDER BY id_funcionario) INTO v_chain_mgr_ids
    FROM funcionario WHERE cargo = 'gestor_cadeia';

    v_num_hotels  := array_length(v_hotel_ids, 1);
    v_num_clients := array_length(v_client_ids, 1);

    CREATE TEMP TABLE tmp_quartos_manutencao ON COMMIT DROP AS
    SELECT id_quarto FROM quarto WHERE estado_manutencao = 'em_manutencao';

    UPDATE quarto SET estado_manutencao = 'livre_limpo'
    WHERE id_quarto IN (SELECT id_quarto FROM tmp_quartos_manutencao);

    FOR h_idx IN 1..v_num_hotels LOOP
        SELECT
            ARRAY_AGG(q.id_quarto ORDER BY q.id_quarto),
            ARRAY_AGG(tq.capacidade_maxima ORDER BY q.id_quarto),
            ARRAY_AGG(tq.preco_noite ORDER BY q.id_quarto),
            ARRAY_AGG(q.estado_manutencao ORDER BY q.id_quarto)
        INTO v_room_ids, v_room_caps, v_room_precos, v_room_estados
        FROM quarto q
        JOIN tipo_quarto tq ON tq.id_tipo_quarto = q.id_tipo_quarto
        WHERE q.id_hotel = v_hotel_ids[h_idx];

        SELECT ARRAY_AGG(id_funcionario ORDER BY id_funcionario)
        INTO v_func_ids
        FROM funcionario
        WHERE id_hotel = v_hotel_ids[h_idx];
        v_num_funcs := COALESCE(array_length(v_func_ids, 1), 0);

        -- Exclui 'Late Check-out' para manter 0 utilizações (Q04)
        SELECT
            ARRAY_AGG(s.id_servico ORDER BY s.id_servico),
            ARRAY_AGG(s.preco_unitario ORDER BY s.id_servico)
        INTO v_serv_ids, v_serv_precos
        FROM hotel_servico hs
        JOIN servico s ON s.id_servico = hs.id_servico
        WHERE hs.id_hotel = v_hotel_ids[h_idx]
          AND s.nome_servico <> 'Late Check-out';
        v_num_serv := COALESCE(array_length(v_serv_ids, 1), 0);

        -- A) Quartos 1..18: reservas de 1 quarto sem sobreposição (RN03)
        FOR r_idx IN 1..18 LOOP
            v_curr := v_start_date + floor(random() * 5)::INT;
            v_limit := CASE WHEN v_room_ids[r_idx] IN (SELECT id_quarto FROM tmp_quartos_manutencao) THEN v_today - 10 ELSE v_end_date END;
            v_today_clamped := FALSE;

            WHILE v_curr < v_limit LOOP
                v_nights := 1 + floor(random() * 4)::INT;

                -- Garante várias reservas com check-in hoje para Q06
                IF NOT v_today_clamped AND (r_idx % 4 = 0) AND v_curr BETWEEN (v_today - 5) AND v_today THEN
                    v_curr := v_today;
                    v_today_clamped := TRUE;
                END IF;

                v_checkin  := v_curr;
                v_checkout := v_checkin + v_nights;

                IF v_checkout < v_today THEN
                    v_estado := CASE WHEN random() < 0.88 THEN 'concluida' ELSE 'cancelada' END;
                ELSIF v_checkin <= v_today AND v_checkout >= v_today THEN
                    v_estado := CASE
                        WHEN random() < 0.70 THEN 'confirmada'
                        WHEN random() < 0.90 THEN 'pendente'
                        ELSE 'cancelada'
                    END;
                ELSE
                    v_estado := CASE
                        WHEN random() < 0.65 THEN 'confirmada'
                        WHEN random() < 0.90 THEN 'pendente'
                        ELSE 'cancelada'
                    END;
                END IF;

                v_data_criacao := LEAST(v_checkin - (1 + floor(random() * 45))::INT, v_today);
                v_ts_criacao   := LEAST(
                    v_data_criacao::TIMESTAMP
                    + make_interval(
                        hours => floor(random() * 24)::INT,
                        mins  => floor(random() * 60)::INT,
                        secs  => floor(random() * 60)::INT
                    ),
                    CURRENT_TIMESTAMP::TIMESTAMP
                );

                v_id_cliente := v_client_ids[1 + LEAST(floor(random() * v_num_clients)::INT, v_num_clients - 1)];

                IF random() < 0.20 OR v_num_funcs = 0 THEN
                    v_id_func := NULL;
                ELSIF random() < 0.05 THEN
                    v_id_func := v_chain_mgr_ids[1 + LEAST(floor(random() * array_length(v_chain_mgr_ids, 1))::INT, array_length(v_chain_mgr_ids, 1) - 1)];
                ELSE
                    v_id_func := v_func_ids[1 + LEAST(floor(random() * v_num_funcs)::INT, v_num_funcs - 1)];
                END IF;

                v_cap_total    := v_room_caps[r_idx];
                v_num_hospedes := 1 + LEAST(floor(random() * v_cap_total)::INT, v_cap_total - 1);

                INSERT INTO reserva (
                    id_cliente, id_funcionario, estado_reserva, num_hospedes, data_criacao, data_checkin, data_checkout
                ) VALUES (
                    v_id_cliente, v_id_func, v_estado, v_num_hospedes, v_ts_criacao, v_checkin, v_checkout
                ) RETURNING id_reserva INTO v_id_reserva;

                INSERT INTO reserva_quarto (id_reserva, id_quarto)
                VALUES (v_id_reserva, v_room_ids[r_idx]);

                v_total_aloj := ROUND((v_nights * v_room_precos[r_idx])::NUMERIC, 2);
                v_total_serv := 0.00;

                IF v_num_serv > 0 THEN
                    v_num_add_serv := CASE
                        WHEN random() < 0.30 THEN 0
                        WHEN random() < 0.70 THEN 1
                        WHEN random() < 0.90 THEN 2
                        ELSE LEAST(3, v_num_serv)
                    END;

                    IF v_num_add_serv > 0 THEN
                        v_s_offset := 1 + LEAST(floor(random() * v_num_serv)::INT, v_num_serv - 1);
                        FOR k IN 0..(v_num_add_serv - 1) LOOP
                            v_s_pos := ((v_s_offset + k - 1) % v_num_serv) + 1;
                            v_qty   := 1 + floor(random() * v_num_hospedes)::INT;
                            v_preco_apl := CASE
                                WHEN random() < 0.10 THEN ROUND((v_serv_precos[v_s_pos] * 0.90)::NUMERIC, 2)
                                ELSE v_serv_precos[v_s_pos]
                            END;
                            v_data_serv := v_checkin + LEAST(floor(random() * v_nights)::INT, v_nights - 1);

                            INSERT INTO reserva_servico (id_reserva, id_servico, data_servico, quantidade, preco_aplicado)
                            VALUES (v_id_reserva, v_serv_ids[v_s_pos], v_data_serv, v_qty, v_preco_apl);

                            v_total_serv := v_total_serv + (v_qty * v_preco_apl);
                        END LOOP;
                    END IF;
                END IF;

                v_total_res := GREATEST(v_total_aloj + v_total_serv, 1.00);
                v_num_prest := CASE WHEN random() < 0.80 THEN 1 ELSE 2 END;

                IF v_num_prest = 1 THEN
                    v_val_p1 := v_total_res;
                    IF v_estado = 'concluida' THEN
                        v_est_p1 := 'pago';
                        v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                        v_dt_p1  := v_data_criacao + floor(random() * GREATEST(1, (LEAST(v_checkout, v_today) - v_data_criacao)))::INT;
                    ELSIF v_estado = 'cancelada' THEN
                        IF random() < 0.50 THEN
                            v_est_p1 := 'reembolsado';
                            v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                            v_dt_p1  := v_data_criacao + floor(random() * GREATEST(1, (LEAST(v_checkout, v_today) - v_data_criacao)))::INT;
                        ELSE
                            v_est_p1 := 'pendente';
                            v_met_p1 := NULL;
                            v_dt_p1  := NULL;
                        END IF;
                    ELSIF v_estado = 'confirmada' AND v_checkin <> v_today THEN
                        v_est_p1 := 'pago';
                        v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                        v_dt_p1  := v_data_criacao + floor(random() * GREATEST(1, (LEAST(v_checkout, v_today) - v_data_criacao)))::INT;
                    ELSE
                        v_est_p1 := 'pendente';
                        v_met_p1 := NULL;
                        v_dt_p1  := NULL;
                    END IF;

                    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
                    VALUES (v_id_reserva, 1, v_val_p1, v_met_p1, v_est_p1, v_data_criacao, v_dt_p1);
                ELSE
                    v_val_p1 := ROUND((v_total_res * 0.50)::NUMERIC, 2);
                    v_val_p2 := GREATEST(v_total_res - v_val_p1, 0.01);

                    IF v_estado = 'concluida' THEN
                        v_est_p1 := 'pago'; v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                        v_dt_p1  := v_data_criacao;
                        v_est_p2 := 'pago'; v_met_p2 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                        v_dt_p2  := LEAST(v_checkout, v_today);
                    ELSIF v_estado = 'cancelada' THEN
                        v_est_p1 := 'reembolsado'; v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                        v_dt_p1  := v_data_criacao;
                        v_est_p2 := 'pendente'; v_met_p2 := NULL; v_dt_p2 := NULL;
                    ELSIF v_estado = 'confirmada' THEN
                        v_est_p1 := 'pago'; v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                        v_dt_p1  := v_data_criacao;
                        v_est_p2 := 'pendente'; v_met_p2 := NULL; v_dt_p2 := NULL;
                    ELSE
                        v_est_p1 := 'pendente'; v_met_p1 := NULL; v_dt_p1 := NULL;
                        v_est_p2 := 'pendente'; v_met_p2 := NULL; v_dt_p2 := NULL;
                    END IF;

                    INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
                    VALUES
                        (v_id_reserva, 1, v_val_p1, v_met_p1, v_est_p1, v_data_criacao, v_dt_p1),
                        (v_id_reserva, 2, v_val_p2, v_met_p2, v_est_p2, v_checkin, v_dt_p2);
                END IF;

                v_curr := v_checkout + 1 + floor(random() * 6)::INT;
            END LOOP;
        END LOOP;

        -- B) Par de quartos 19 e 20: reservas multi-quarto do mesmo hotel
        r_idx := 19;
        v_r2  := 20;
        v_curr := v_start_date + floor(random() * 5)::INT;
        v_limit := CASE
            WHEN v_room_ids[r_idx] IN (SELECT id_quarto FROM tmp_quartos_manutencao) OR v_room_estados[v_r2] = 'em_manutencao'
            THEN v_today - 10 ELSE v_end_date
        END;

        WHILE v_curr < v_limit LOOP
            v_nights   := 2 + floor(random() * 4)::INT;
            v_checkin  := v_curr;
            v_checkout := v_checkin + v_nights;

            IF v_checkout < v_today THEN
                v_estado := CASE WHEN random() < 0.88 THEN 'concluida' ELSE 'cancelada' END;
            ELSIF v_checkin <= v_today AND v_checkout >= v_today THEN
                v_estado := 'confirmada';
            ELSE
                v_estado := CASE WHEN random() < 0.75 THEN 'confirmada' ELSE 'pendente' END;
            END IF;

            v_data_criacao := LEAST(v_checkin - (2 + floor(random() * 40))::INT, v_today);
            v_ts_criacao   := LEAST(
                v_data_criacao::TIMESTAMP
                + make_interval(
                    hours => floor(random() * 24)::INT,
                    mins  => floor(random() * 60)::INT,
                    secs  => floor(random() * 60)::INT
                ),
                CURRENT_TIMESTAMP::TIMESTAMP
            );

            v_id_cliente := v_client_ids[1 + LEAST(floor(random() * v_num_clients)::INT, v_num_clients - 1)];
            v_id_func    := CASE WHEN random() < 0.15 OR v_num_funcs = 0 THEN NULL
                                 ELSE v_func_ids[1 + LEAST(floor(random() * v_num_funcs)::INT, v_num_funcs - 1)] END;

            v_cap_total    := v_room_caps[r_idx] + v_room_caps[v_r2];
            v_num_hospedes := GREATEST(2, 1 + LEAST(floor(random() * v_cap_total)::INT, v_cap_total - 1));

            INSERT INTO reserva (
                id_cliente, id_funcionario, estado_reserva, num_hospedes, data_criacao, data_checkin, data_checkout
            ) VALUES (
                v_id_cliente, v_id_func, v_estado, v_num_hospedes, v_ts_criacao, v_checkin, v_checkout
            ) RETURNING id_reserva INTO v_id_reserva;

            INSERT INTO reserva_quarto (id_reserva, id_quarto)
            VALUES (v_id_reserva, v_room_ids[r_idx]), (v_id_reserva, v_room_ids[v_r2]);

            v_total_res := ROUND((v_nights * (v_room_precos[r_idx] + v_room_precos[v_r2]))::NUMERIC, 2);

            IF v_num_serv > 0 THEN
                v_s_pos := 1 + LEAST(floor(random() * v_num_serv)::INT, v_num_serv - 1);
                v_qty   := v_num_hospedes;
                v_preco_apl := v_serv_precos[v_s_pos];
                INSERT INTO reserva_servico (id_reserva, id_servico, data_servico, quantidade, preco_aplicado)
                VALUES (v_id_reserva, v_serv_ids[v_s_pos], v_checkin, v_qty, v_preco_apl);
                v_total_res := v_total_res + (v_qty * v_preco_apl);
            END IF;

            IF v_estado = 'concluida' OR (v_estado = 'confirmada' AND v_checkin <> v_today) THEN
                v_est_p1 := 'pago';
                v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                v_dt_p1  := LEAST(v_checkout, v_today);
            ELSIF v_estado = 'cancelada' THEN
                v_est_p1 := 'reembolsado';
                v_met_p1 := v_metodos[1 + LEAST(floor(random() * 6)::INT, 5)];
                v_dt_p1  := LEAST(v_checkout, v_today);
            ELSE
                v_est_p1 := 'pendente';
                v_met_p1 := NULL;
                v_dt_p1  := NULL;
            END IF;

            INSERT INTO pagamento (id_reserva, numero_prestacao, valor_prestacao, metodo_pagamento, estado_pagamento, data_prevista, data_pagamento)
            VALUES (v_id_reserva, 1, v_total_res, v_met_p1, v_est_p1, v_data_criacao, v_dt_p1);

            v_curr := v_checkout + 2 + floor(random() * 6)::INT;
        END LOOP;
    END LOOP;

    UPDATE quarto SET estado_manutencao = 'em_manutencao'
    WHERE id_quarto IN (SELECT id_quarto FROM tmp_quartos_manutencao);
END $$;

COMMIT;

-- Resumo final dos registos gerados
SELECT tabela, registos
FROM (
    SELECT 'hotel'           AS tabela, COUNT(*) AS registos FROM hotel
    UNION ALL SELECT 'tipo_quarto',     COUNT(*) FROM tipo_quarto
    UNION ALL SELECT 'quarto',          COUNT(*) FROM quarto
    UNION ALL SELECT 'servico',         COUNT(*) FROM servico
    UNION ALL SELECT 'hotel_servico',   COUNT(*) FROM hotel_servico
    UNION ALL SELECT 'cliente',         COUNT(*) FROM cliente
    UNION ALL SELECT 'funcionario',     COUNT(*) FROM funcionario
    UNION ALL SELECT 'reserva',         COUNT(*) FROM reserva
    UNION ALL SELECT 'reserva_quarto',  COUNT(*) FROM reserva_quarto
    UNION ALL SELECT 'reserva_servico', COUNT(*) FROM reserva_servico
    UNION ALL SELECT 'pagamento',       COUNT(*) FROM pagamento
) t
UNION ALL
SELECT 'TOTAL', SUM(registos)
FROM (
    SELECT COUNT(*) AS registos FROM hotel
    UNION ALL SELECT COUNT(*) FROM tipo_quarto
    UNION ALL SELECT COUNT(*) FROM quarto
    UNION ALL SELECT COUNT(*) FROM servico
    UNION ALL SELECT COUNT(*) FROM hotel_servico
    UNION ALL SELECT COUNT(*) FROM cliente
    UNION ALL SELECT COUNT(*) FROM funcionario
    UNION ALL SELECT COUNT(*) FROM reserva
    UNION ALL SELECT COUNT(*) FROM reserva_quarto
    UNION ALL SELECT COUNT(*) FROM reserva_servico
    UNION ALL SELECT COUNT(*) FROM pagamento
) tot;