# frozen_string_literal: true

# exportacao em pdf do extrato e historico de refeicoes do estudante da issue 11
class ExportacaoHistorico
  MSG_FALHA = 'Não foi possível gerar o extrato em PDF. Tente novamente mais tarde.'

  FAIXAS_REFEICAO = {
    'Café da Manhã' => 6...11,
    'Almoço' => 11...16,
    'Jantar' => 16...23
  }.freeze

  Resultado = Struct.new(:pdf, :arquivo, :erro, :status, keyword_init: true) do
    def self.recusado(erro, status = :unprocessable_content)
      new(erro: erro, status: status)
    end

    def sucesso?
      erro.blank?
    end
  end

  def initialize(usuario:, data_inicial: nil, data_final: nil, periodo_referencia: nil,
                 tipo_refeicao: nil, restaurante: nil)
    @usuario = usuario
    @data_inicial = data_inicial.to_s.strip.presence
    @data_final = data_final.to_s.strip.presence
    @periodo_referencia = periodo_referencia.to_s.strip.presence
    @tipo_refeicao = tipo_refeicao.to_s.strip.presence
    @restaurante = restaurante.to_s.strip.presence
  end

  def call
    extrato = ExtratoHistorico.new(usuario: @usuario, data_inicial: @data_inicial, data_final: @data_final).call
    return Resultado.recusado(extrato.erro) unless extrato.valido?

    refeicoes = filtrar_refeicoes(extrato.refeicoes)
    gerar(extrato.recargas, refeicoes)
  end

  private

  def filtrar_refeicoes(refeicoes)
    lista = refeicoes
    lista = filtrar_por_restaurante(lista) if @restaurante
    lista = filtrar_por_tipo_refeicao(lista) if @tipo_refeicao
    lista
  end

  def filtrar_por_restaurante(refeicoes)
    nome_base = @restaurante.sub(/\s*\(.*\)\z/, '').strip
    refeicoes.select { |acesso| acesso.restaurant.name.casecmp?(nome_base) }
  end

  def filtrar_por_tipo_refeicao(refeicoes)
    faixa = FAIXAS_REFEICAO[@tipo_refeicao]
    return refeicoes unless faixa

    refeicoes.select { |acesso| faixa.cover?(acesso.occurred_at.in_time_zone.hour) }
  end

  def gerar(recargas, refeicoes)
    Resultado.new(pdf: GeradorPdf.gerar(linhas: linhas(recargas, refeicoes)), arquivo: nome_do_arquivo)
  rescue StandardError => erro # rubocop:disable Naming/RescuedExceptionsVariableName
    Rails.logger.error("falha ao gerar o pdf do extrato: #{erro.class} #{erro.message}")
    Resultado.recusado(MSG_FALHA, :internal_server_error)
  end

  def nome_do_arquivo
    "extrato_historico_#{@usuario.matricula}.pdf"
  end

  def linhas(recargas, refeicoes)
    cabecalho(recargas, refeicoes) + secao_recargas(recargas) + secao_refeicoes(refeicoes)
  end

  def cabecalho(recargas, refeicoes)
    total_gasto = refeicoes.sum { |acesso| acesso.valor_cobrado.to_d }
    total_recarregado = recargas.select(&:aprovada?).sum(&:valor)

    ['Extrato e Histórico de Refeições',
     "Estudante: #{@usuario.nome} (#{@usuario.matricula})",
     *filtros_aplicados,
     "Total Gasto no Mês: #{valor_br(total_gasto)}",
     "Refeições Realizadas: #{refeicoes.size}",
     "Total Recarregado: #{valor_br(total_recarregado)}",
     '']
  end

  def filtros_aplicados
    [
      ("Período de referência: #{@periodo_referencia}" if @periodo_referencia),
      ("Período: #{@data_inicial || '...'} a #{@data_final || '...'}" if @data_inicial || @data_final),
      ("Tipo de refeição: #{@tipo_refeicao}" if @tipo_refeicao),
      ("Restaurante: #{@restaurante}" if @restaurante)
    ].compact
  end

  def secao_recargas(recargas)
    cabecalho_secao = ['Extrato de Recargas', 'Data e hora | Método | Valor | Status']
    itens = recargas.map do |recarga|
      metodo = recarga.metodo == 'pix' ? 'PIX' : 'Cartão de crédito'
      [I18n.l(recarga.created_at, format: '%d/%m/%Y %H:%M'), metodo, valor_br(recarga.valor),
       recarga.status.capitalize].join(' | ')
    end
    cabecalho_secao + (itens.presence || ['Nenhuma recarga encontrada']) + ['']
  end

  def secao_refeicoes(refeicoes)
    cabecalho_secao = ['Histórico de Refeições', 'Data e hora | Restaurante | Catraca | Valor']
    itens = refeicoes.map do |acesso|
      [I18n.l(acesso.occurred_at, format: '%d/%m/%Y %H:%M'), acesso.restaurant.name,
       acesso.catraca, valor_br(acesso.valor_cobrado)].join(' | ')
    end
    cabecalho_secao + (itens.presence || ['Nenhuma refeição encontrada'])
  end

  def valor_br(valor)
    format('R$ %.2f', valor.to_d).tr('.', ',')
  end
end