class Api::V1::Accounts::Integrations::AppsController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?, except: [:index, :show]
  before_action :fetch_apps, only: [:index]
  before_action :fetch_app, only: [:show]

  def index; end

  def show; end

  def openai_prompts
    prompts = {}
    prompt_files = ['ai_direct', 'reply', 'summary']
    
    prompt_files.each do |file_name|
      path = Rails.root.join('lib/integrations/openai/openai_prompts', "#{file_name}.txt")
      prompts[file_name] = path.read if path.exist?
    end
    
    render json: { prompts: prompts }
  end

  private

  def fetch_apps
    @apps = Integrations::App.all.select { |app| app.active?(Current.account) }
  end

  def fetch_app
    @app = Integrations::App.find(id: params[:id])
  end
end
