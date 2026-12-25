-- ============================================================================
-- 7.3. Triggers
-- ============================================================================

-- psql -U postgres -d postgres -f sql/7.3.triggers.sql
\c hotel_db
\encoding UTF8

-- =========================================================================
-- Trigger 1: Disponibilidade, mesmo hotel e RN03 (overbooking)
-- =========================================================================

CREATE OR REPLACE FUNCTION validarReserva_Function()
RETURNS TRIGGER AS $$
DECLARE
    v_estado_quarto  VARCHAR(20);
    v_id_hotel       INTEGER;
    v_quarto_ignorar INTEGER;
    v_checkin        DATE;
    v_checkout       DATE;
    v_estado_reserva VARCHAR(20);
BEGIN
    IF TG_OP = 'UPDATE' THEN
        v_quarto_ignorar := OLD.id_quarto;
    END IF;

    -- Vai ao quarto buscar o estado de manutenção e o hotel a que pertence
    SELECT estado_manutencao, id_hotel
      INTO v_estado_quarto, v_id_hotel
    FROM quarto
    WHERE id_quarto = NEW.id_quarto;

    IF v_estado_quarto = 'em_manutencao' THEN
        RAISE EXCEPTION 'O quarto % não está disponível por se encontrar em manutenção.', NEW.id_quarto;
    END IF;

    -- Garante que todos os quartos da mesma reserva pertencem ao mesmo hotel
    IF EXISTS (
        SELECT 1
        FROM reserva_quarto rq
        JOIN quarto q ON rq.id_quarto = q.id_quarto
        WHERE rq.id_reserva = NEW.id_reserva
          AND (v_quarto_ignorar IS NULL OR rq.id_quarto <> v_quarto_ignorar)
          AND q.id_hotel <> v_id_hotel
    ) THEN
        RAISE EXCEPTION 'Inconsistência de hotel: todos os quartos da reserva % devem pertencer ao mesmo hotel (quarto % pertence ao hotel %).',
            NEW.id_reserva, NEW.id_quarto, v_id_hotel;
    END IF;

    -- Vai à reserva buscar as datas e o estado atual
    SELECT data_checkin, data_checkout, estado_reserva
      INTO v_checkin, v_checkout, v_estado_reserva
    FROM reserva
    WHERE id_reserva = NEW.id_reserva;

    -- Se a reserva estiver cancelada, o quarto não fica ocupado
    IF v_estado_reserva = 'cancelada' THEN
        RETURN NEW;
    END IF;

    -- Verifica sobreposição de datas com outras reservas ativas para o mesmo quarto (RN03)
    IF EXISTS (
        SELECT 1
        FROM reserva_quarto rq
        JOIN reserva r ON rq.id_reserva = r.id_reserva
        WHERE rq.id_quarto = NEW.id_quarto
          AND rq.id_reserva <> NEW.id_reserva
          AND r.estado_reserva IN ('pendente', 'confirmada', 'concluida')
          AND r.data_checkin < v_checkout
          AND r.data_checkout > v_checkin
    ) THEN
        RAISE EXCEPTION 'Overbooking detetado: o quarto % já está reservado entre % e %.',
            NEW.id_quarto, v_checkin, v_checkout;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_validarReserva ON reserva_quarto;
CREATE TRIGGER trg_validarReserva
BEFORE INSERT OR UPDATE ON reserva_quarto
FOR EACH ROW
EXECUTE FUNCTION validarReserva_Function();

-- =========================================================================
-- Trigger 2: Capacidade total dos quartos >= num_hospedes (RN04)
-- DEFERRABLE INITIALLY DEFERRED para permitir inserir vários quartos numa mesma transação antes de validar o somatório no COMMIT.
-- =========================================================================
CREATE OR REPLACE FUNCTION validarCapacidadeReserva_Function()
RETURNS TRIGGER AS $$
DECLARE
    v_id_reserva       INTEGER;
    v_estado_reserva   VARCHAR(20);
    v_num_hospedes     INTEGER;
    v_capacidade_total INTEGER;
BEGIN
    IF TG_OP = 'DELETE' THEN -- caso seja um DELETE, ele utiliza o ID do registo removido. Caso contrário usa o ID do registo
        v_id_reserva := OLD.id_reserva;                                                 -- inserido ou atualizado
    ELSE
        v_id_reserva := NEW.id_reserva;
    END IF;

    -- vai à reserva buscar o estado da mesma e a quantidade de hóspedes
    SELECT estado_reserva, num_hospedes
      INTO v_estado_reserva, v_num_hospedes
    FROM reserva
    WHERE id_reserva = v_id_reserva;

    -- Ignora se a reserva já não existir ou estiver cancelada
    IF NOT FOUND OR v_estado_reserva = 'cancelada' THEN
        RETURN NULL;
    END IF;

    -- soma a capacidade máxima de todos os quartos associados à reserva descobrindo a total
    SELECT COALESCE(SUM(tq.capacidade_maxima), 0)
      INTO v_capacidade_total
    FROM reserva_quarto rq
    JOIN quarto q ON rq.id_quarto = q.id_quarto
    JOIN tipo_quarto tq ON q.id_tipo_quarto = tq.id_tipo_quarto
    WHERE rq.id_reserva = v_id_reserva;

    -- CASO o número de hospedes seja superior à capacidade total, ele lança a exceção
    IF v_num_hospedes > v_capacidade_total THEN
        RAISE EXCEPTION 'Capacidade insuficiente na reserva %: % hóspedes para capacidade total de % lugares.',
            v_id_reserva, v_num_hospedes, v_capacidade_total;
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_validarCapacidadeReserva ON reserva_quarto;
CREATE CONSTRAINT TRIGGER trg_validarCapacidadeReserva
AFTER INSERT OR UPDATE OR DELETE ON reserva_quarto
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION validarCapacidadeReserva_Function();

DROP TRIGGER IF EXISTS trg_validarCapacidadeAlteracaoReserva ON reserva;
CREATE CONSTRAINT TRIGGER trg_validarCapacidadeAlteracaoReserva
AFTER UPDATE OF num_hospedes, estado_reserva ON reserva
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION validarCapacidadeReserva_Function();

-- =========================================================================
-- Trigger 3: Serviços da reserva devem existir em hotel_servico do hotel
-- =========================================================================
CREATE OR REPLACE FUNCTION validarServicoHotel_Function()
RETURNS TRIGGER AS $$
DECLARE
    v_id_hotel INTEGER;
BEGIN
    -- Obtém o hotel da reserva através dos quartos associados (todos do mesmo hotel)
    SELECT q.id_hotel
      INTO v_id_hotel
    FROM reserva_quarto rq
    JOIN quarto q ON rq.id_quarto = q.id_quarto
    WHERE rq.id_reserva = NEW.id_reserva
    LIMIT 1;

    -- se a reserva ainda não tiver quartos associados, não é possível identificar o hotel e lança RAISE EXCEPTION
    IF v_id_hotel IS NULL THEN
        RAISE EXCEPTION 'Não é possível adicionar o serviço % à reserva % porque esta ainda não tem quartos associados.',
            NEW.id_servico, NEW.id_reserva;
    END IF;

    -- se o serviço escolhido não existir no 'hotel_servico' desse hotel, ele rejeita e lança RAISE EXCEPTION
    IF NOT EXISTS (
        SELECT 1
        FROM hotel_servico hs
        WHERE hs.id_hotel = v_id_hotel
          AND hs.id_servico = NEW.id_servico
    ) THEN
        RAISE EXCEPTION 'O serviço % não está disponível no hotel % (reserva %).',
            NEW.id_servico, v_id_hotel, NEW.id_reserva;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_validarServicoHotel ON reserva_servico;
CREATE TRIGGER trg_validarServicoHotel
BEFORE INSERT OR UPDATE ON reserva_servico
FOR EACH ROW
EXECUTE FUNCTION validarServicoHotel_Function();

-- =========================================================================
-- Trigger 4: Controlo de pagamentos e confirmação automática
-- =========================================================================

CREATE OR REPLACE FUNCTION gerirPagamento_Function()
RETURNS TRIGGER AS $$
DECLARE
    v_estado_reserva  VARCHAR(20);
    v_noites          INTEGER;
    v_total_quartos   NUMERIC(10, 2);
    v_total_servicos  NUMERIC(10, 2);
    v_valor_estadia   NUMERIC(10, 2);
    v_total_pago      NUMERIC(10, 2);
BEGIN
    -- Vai á reserva buscar o número de noites e o estado atual --
    SELECT estado_reserva, (data_checkout - data_checkin)
      INTO v_estado_reserva, v_noites
    FROM reserva
    WHERE id_reserva = NEW.id_reserva;

    -- Não permite registar pagamentos novos numa reserva cancelada --
    IF v_estado_reserva = 'cancelada' AND NEW.estado_pagamento = 'pago' THEN
        RAISE EXCEPTION 'Não é possível registar pagamentos na reserva % porque esta foi cancelada.', NEW.id_reserva;
    END IF;

    -- Calcula o valor total da estadia (quartos + serviços associados) --
    SELECT COALESCE(SUM(tq.preco_noite * v_noites), 0)
      INTO v_total_quartos
    FROM reserva_quarto rq
    JOIN quarto q ON rq.id_quarto = q.id_quarto
    JOIN tipo_quarto tq ON q.id_tipo_quarto = tq.id_tipo_quarto
    WHERE rq.id_reserva = NEW.id_reserva;

    SELECT COALESCE(SUM(quantidade * preco_aplicado), 0)
      INTO v_total_servicos
    FROM reserva_servico
    WHERE id_reserva = NEW.id_reserva;

    v_valor_estadia := v_total_quartos + v_total_servicos;

    -- Soma todas as prestações pagas para esta reserva --
    SELECT COALESCE(SUM(valor_prestacao), 0)
      INTO v_total_pago
    FROM pagamento
    WHERE id_reserva = NEW.id_reserva
      AND estado_pagamento = 'pago';

    -- Impede que a soma das prestações pagas ultrapasse o valor total da estadia --
    IF v_total_pago > v_valor_estadia THEN
        RAISE EXCEPTION 'Pagamento inválido: total pago (%€) excede o valor calculado da estadia (%€).',
            v_total_pago, v_valor_estadia;
    END IF;

    -- Se o valor total da estadia ficar todo pago e esta, estar no estado 'pendente', confirma automaticamente a reserva, passando para 'confirmada' --
    IF v_valor_estadia > 0 AND v_total_pago = v_valor_estadia AND v_estado_reserva = 'pendente' THEN
        UPDATE reserva
        SET estado_reserva = 'confirmada'
        WHERE id_reserva = NEW.id_reserva;
    END IF;

    RETURN NULL; 
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_gerirPagamento ON pagamento;
CREATE TRIGGER trg_gerirPagamento
AFTER INSERT OR UPDATE ON pagamento
FOR EACH ROW
EXECUTE FUNCTION gerirPagamento_Function();