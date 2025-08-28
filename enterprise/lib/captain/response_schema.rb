# Заглушка для enterprise/lib/captain/response_schema.rb
# Заменяет отсутствующую зависимость RubyLLM

# Простая заглушка для RubyLLM::Schema
module RubyLLM
  class Schema
    def self.string(name, description: nil)
      # Заглушка - ничего не делает
    end
  end
end

class Captain::ResponseSchema < RubyLLM::Schema
  string :response, description: 'The message to send to the user'
  string :reasoning, description: "Agent's thought process"
end
