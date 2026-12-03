# Namespace das funcionalidades da aplicacao de controle do operador.
module Operador
  # Controla a autenticacao e o encerramento de sessao dos operadores do RU.
  class SessoesController < ApplicationController
    layout 'operador'

    # Exibe a tela de autenticacao do operador.
    # args: nenhum.
    # retorna: renderiza a view operador/sessoes/new.
    # efeito: nenhum.
    def new; end

    # Autentica as credenciais do operador e inicia a sessao.
    # args: nenhum, matricula e senha vem de params.
    # retorna: redireciona para admin_restaurantes_path ou renderiza :new com status 422.
    # efeito: grava session[:user_id] no sucesso ou define flash.now[:alert] no erro.
    def create
      return render_erro('Preencha todos os campos obrigatórios') if credenciais_em_branco?

      user = autenticar_operador
      return render_erro('Credenciais inválidas') unless user

      session[:user_id] = user.id
      redirect_to admin_restaurantes_path, notice: 'Sessão autenticada com sucesso'
    end

    # Encerra a sessao atual do operador.
    # args: nenhum.
    # retorna: redireciona para operador_entrar_path.
    # efeito: remove :user_id da sessao.
    def destroy
      session.delete(:user_id)
      redirect_to operador_entrar_path
    end