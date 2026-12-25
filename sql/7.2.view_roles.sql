-- ============================================================================
-- 7.2. Vistas e Papéis (+ Acesso)
-- ============================================================================

--psql -U postgres -d hotel_db -f sql/7.2.view_roles.sql
\encoding UTF8

----------------------------------------------------------------------------
--    Limpeza para garantir recriação previsível da base de dados
----------------------------------------------------------------------------

-- ordem inversa de dependência para nao bloquear operaçoes e nem receber erros de vista "partida"
DROP VIEW IF EXISTS vw_reservas_porto;
DROP VIEW IF EXISTS vw_resumo_financeiro_reserva;
DROP VIEW IF EXISTS vw_faturacao_mensal_hotel;
DROP VIEW IF EXISTS vw_quartos_porto;
DROP VIEW IF EXISTS vw_funcionarios_porto;

DROP USER IF EXISTS user_rec_porto, user_gestor_porto, user_gestor_cadeia;
DROP OWNED BY role_rececionista_porto, role_gestor_hotel_porto, role_gestor_cadeia;
DROP ROLE IF EXISTS role_rececionista_porto, role_gestor_hotel_porto, role_gestor_cadeia;

BEGIN;

-----------------
--    VISTAS
-----------------

CREATE VIEW vw_resumo_financeiro_reserva AS
WITH alojamento AS (
    SELECT
        rq.id_reserva,
        MIN(q.id_hotel) AS id_hotel,
        COUNT(rq.id_quarto) AS num_quartos,
        SUM((r.data_checkout - r.data_checkin) * tq.preco_noite) AS total_alojamento
    FROM reserva r
    INNER JOIN reserva_quarto rq ON rq.id_reserva = r.id_reserva
    INNER JOIN quarto q ON q.id_quarto = rq.id_quarto
    INNER JOIN tipo_quarto tq ON tq.id_tipo_quarto = q.id_tipo_quarto
    GROUP BY rq.id_reserva
), servicos AS (
    SELECT
        rs.id_reserva,
        SUM(rs.quantidade * rs.preco_aplicado) AS total_servicos
    FROM reserva_servico rs
    GROUP BY rs.id_reserva
), pagamentos AS (
    SELECT
        p.id_reserva,
        SUM(CASE WHEN p.estado_pagamento = 'pago' THEN p.valor_prestacao ELSE 0 END) AS total_pago,
        SUM(CASE WHEN p.estado_pagamento = 'pendente' THEN p.valor_prestacao ELSE 0 END) AS total_pendente
    FROM pagamento p
    GROUP BY p.id_reserva
) 
SELECT
    r.id_reserva,
    a.id_hotel,
    h.nome_hotel,
    r.id_cliente,
    c.nome AS nome_cliente,
    r.data_checkin,
    r.data_checkout,
    (r.data_checkout - r.data_checkin) AS num_noites,
    r.estado_reserva,
    -- caso alojamento.num_quartos for null, coloca zero nele já que algum valor + null dá null
    COALESCE(a.num_quartos, 0) AS num_quartos,
    COALESCE(a.total_alojamento, 0) AS total_alojamento,
    COALESCE(s.total_servicos, 0) AS total_servicos,
    COALESCE(a.total_alojamento, 0) + COALESCE(s.total_servicos, 0) AS valor_total_reserva,
    COALESCE(pg.total_pago, 0) AS total_pago,
    COALESCE(pg.total_pendente, 0) AS total_pendente
FROM reserva r
INNER JOIN cliente c ON c.id_cliente = r.id_cliente
LEFT JOIN alojamento a ON a.id_reserva = r.id_reserva
LEFT JOIN hotel h ON h.id_hotel = a.id_hotel
LEFT JOIN servicos s ON s.id_reserva = r.id_reserva
LEFT JOIN pagamentos pg ON pg.id_reserva = r.id_reserva;

CREATE VIEW vw_reservas_porto AS
SELECT
    id_reserva,
    nome_hotel,
    id_cliente,
    nome_cliente,
    data_checkin,
    data_checkout,
    num_noites,
    estado_reserva,
    num_quartos,
    valor_total_reserva,
    total_pago,
    total_pendente
FROM vw_resumo_financeiro_reserva
WHERE id_hotel = 1;

CREATE VIEW vw_faturacao_mensal_hotel AS
WITH reserva_hotel AS (
    SELECT DISTINCT
        rq.id_reserva,
        q.id_hotel
    FROM reserva_quarto rq
    INNER JOIN quarto q ON q.id_quarto = rq.id_quarto
)
SELECT
    h.id_hotel,
    h.nome_hotel,
    EXTRACT(YEAR FROM p.data_pagamento) AS ano,
    EXTRACT(MONTH FROM p.data_pagamento) AS mes,
    COUNT(DISTINCT p.id_reserva) AS total_reservas_pagas,
    COUNT(p.id_pagamento) AS total_transacoes,
    SUM(p.valor_prestacao) AS receita_total
FROM pagamento p
INNER JOIN reserva_hotel rh ON rh.id_reserva = p.id_reserva
INNER JOIN hotel h ON h.id_hotel = rh.id_hotel
WHERE p.estado_pagamento = 'pago' AND p.data_pagamento IS NOT NULL
GROUP BY
    h.id_hotel,
    h.nome_hotel,
    EXTRACT(YEAR FROM p.data_pagamento),
    EXTRACT(MONTH FROM p.data_pagamento);

CREATE VIEW vw_quartos_porto AS
SELECT
    id_quarto,
    id_hotel,
    id_tipo_quarto,
    num_quarto,
    piso,
    estado_manutencao
FROM quarto
WHERE id_hotel = 1;

CREATE VIEW vw_funcionarios_porto AS
SELECT
    id_funcionario,
    id_hotel,
    nome,
    nif,
    email,
    telemovel,
    cargo,
    data_contratacao
FROM funcionario
WHERE id_hotel = 1 AND cargo <> 'gestor_cadeia';

-----------------
--   PAPEIS
-----------------

CREATE ROLE role_rececionista_porto;
CREATE ROLE role_gestor_hotel_porto;
CREATE ROLE role_gestor_cadeia;

GRANT role_rececionista_porto TO role_gestor_hotel_porto;
GRANT role_gestor_hotel_porto TO role_gestor_cadeia;

CREATE USER user_rec_porto WITH PASSWORD 'rec_porto_pwd';
CREATE USER user_gestor_porto WITH PASSWORD 'gestor_porto_pwd';
CREATE USER user_gestor_cadeia WITH PASSWORD 'gestor_cadeia_pwd';

GRANT role_rececionista_porto TO user_rec_porto;
GRANT role_gestor_hotel_porto TO user_gestor_porto;
GRANT role_gestor_cadeia TO user_gestor_cadeia;

-----------------
--   ACESSOS
-----------------

-- revogar = anular
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;

GRANT USAGE ON SCHEMA public TO role_rececionista_porto;

-- role_rececionista_porto
GRANT SELECT ON hotel, tipo_quarto, servico, hotel_servico TO role_rececionista_porto;
GRANT SELECT, UPDATE ON vw_quartos_porto TO role_rececionista_porto;
GRANT SELECT ON vw_reservas_porto TO role_rececionista_porto;
GRANT SELECT, INSERT, UPDATE ON cliente, reserva, pagamento TO role_rececionista_porto;
GRANT SELECT, INSERT, UPDATE, DELETE ON reserva_quarto, reserva_servico TO role_rececionista_porto;

-- role_gestor_hotel_porto (herda role_rececionista_porto)
GRANT INSERT, DELETE ON vw_quartos_porto TO role_gestor_hotel_porto;
GRANT SELECT, INSERT, UPDATE, DELETE ON vw_funcionarios_porto TO role_gestor_hotel_porto;
GRANT INSERT, UPDATE, DELETE ON hotel_servico TO role_gestor_hotel_porto;
GRANT DELETE ON reserva TO role_gestor_hotel_porto;

-- role_gestor_cadeia (herda role_gestor_hotel_porto)
GRANT SELECT, INSERT, UPDATE, DELETE ON hotel, tipo_quarto, quarto, servico, funcionario, cliente, pagamento TO role_gestor_cadeia;
GRANT SELECT ON vw_resumo_financeiro_reserva, vw_faturacao_mensal_hotel TO role_gestor_cadeia;

COMMIT;