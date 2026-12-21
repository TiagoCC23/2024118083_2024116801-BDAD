-- psql -U postgres -d postgres -f sql/7.3.triggers.sql
\c hotel_db
\encoding UTF8

CREATE OR REPLACE FUNCTION validarReserva_Function()
RETURNS TRIGGER AS $$
DECLARE
    v_estado_quarto VARCHAR(20);
    v_checkin DATE;
    v_checkout DATE;
    v_estado_reserva VARCHAR(20);
BEGIN
    -- Vai ao quarto e procura pelo quarto que está em manutenção --
    SELECT estado_manutencao INTO v_estado_quarto 
    FROM quarto WHERE id_quarto = NEW.id_quarto;

    IF v_estado_quarto IN ('em_manutencao') THEN
        RAISE EXCEPTION 'O quarto % não está disponível por encontrar-se em manutenção.', NEW.id_quarto;
    END IF;


    -- Vai á reserva buscar as datas da reserva e o estado da mesma --
    SELECT data_checkin, data_checkout, estado_reserva INTO v_checkin, v_checkout, v_estado_reserva
    FROM reserva WHERE id_reserva = NEW.id_reserva;

    -- Se a reserva estiver cancelada, o quarto não é ocupado --
    IF v_estado_reserva = 'cancelada' THEN
        RETURN NEW;
    END IF; 

    -- Verifica sobreposição de datas com outras reservas ativas para o mesmo quarto --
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

---------------------------------------------------------------------------------------------------------------------------------------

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