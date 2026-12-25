-- ============================================================================
-- 7.2. Teste de Controlo de Acesso
-- ============================================================================

\encoding UTF8

-- ----------------------------------------------------------------------------
-- 1. TESTES COMO RECECIONISTA DO PORTO (user_rec_porto -> role_rececionista_porto)
-- ----------------------------------------------------------------------------
SET ROLE user_rec_porto;

-- [T1] PERMITIDO: consultar reservas do seu hotel através da vista
SELECT id_reserva, nome_cliente, estado_reserva, valor_total_reserva, total_pago
FROM vw_reservas_porto;

-- [T2] PERMITIDO: atualizar estado de manutenção de um quarto do Porto via vista simples
UPDATE vw_quartos_porto
SET estado_manutencao = 'em_limpeza'
WHERE num_quarto = '101';

-- Repor estado original
UPDATE vw_quartos_porto
SET estado_manutencao = 'livre_limpo'
WHERE num_quarto = '101';

-- [T3] RECUSADO: aceder diretamente à tabela quarto (sem privilégio na tabela base)
SELECT * FROM quarto;

-- [T4] RECUSADO: consultar funcionários (tabela base ou vista)
SELECT * FROM funcionario;
SELECT * FROM vw_funcionarios_porto;

-- [T5] RECUSADO: eliminar cliente (menor privilégio)
DELETE FROM cliente WHERE id_cliente = 1;

-- [T6] RECUSADO: alterar tarifa de tipo de quarto (catálogo apenas de leitura)
UPDATE tipo_quarto SET preco_noite = 50.00 WHERE id_tipo_quarto = 1;

RESET ROLE;

-- ----------------------------------------------------------------------------
-- 2. TESTES COMO GESTOR DO HOTEL PORTO (user_gestor_porto -> role_gestor_hotel_porto)
-- ----------------------------------------------------------------------------
SET ROLE user_gestor_porto;

-- [T7] PERMITIDO (herdado de role_rececionista_porto): consultar reservas do Porto
SELECT id_reserva, nome_cliente, valor_total_reserva
FROM vw_reservas_porto;

-- [T8] PERMITIDO: consultar funcionários do seu hotel via vista
SELECT id_funcionario, nome, cargo FROM vw_funcionarios_porto;

-- [T9] RECUSADO: aceder diretamente à tabela funcionario
SELECT * FROM funcionario;

-- [T10] RECUSADO: consultar faturação agregada de todos os hotéis
SELECT * FROM vw_faturacao_mensal_hotel;

-- [T11] RECUSADO: alterar tarifas globais da cadeia ou eliminar um hotel
UPDATE tipo_quarto SET preco_noite = 50.00 WHERE id_tipo_quarto = 1;
DELETE FROM hotel WHERE id_hotel = 1;

RESET ROLE;

-- ----------------------------------------------------------------------------
-- 3. TESTES COMO GESTOR DE CADEIA (user_gestor_cadeia -> role_gestor_cadeia)
-- ----------------------------------------------------------------------------
SET ROLE user_gestor_cadeia;

-- [T12] PERMITIDO: consultar faturação agregada de todos os hotéis
SELECT * FROM vw_faturacao_mensal_hotel
ORDER BY ano DESC, mes DESC, receita_total DESC;

-- [T13] PERMITIDO: consultar todos os funcionários da cadeia
SELECT id_funcionario, id_hotel, nome, cargo FROM funcionario;

-- [T14] PERMITIDO: atualizar tarifa global de um tipo de quarto (sem persistir)
BEGIN;
UPDATE tipo_quarto SET preco_noite = preco_noite + 10.00 WHERE id_tipo_quarto = 1;
ROLLBACK;

-- [T15] RECUSADO: eliminar tabela (não é owner -> sem autorização de esquema DROP)
BEGIN;
DROP TABLE hotel_servico;
ROLLBACK;

RESET ROLE;