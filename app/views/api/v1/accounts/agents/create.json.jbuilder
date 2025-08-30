json.partial! 'api/v1/models/agent', formats: [:json], resource: @agent
json.invitation_url @invitation_url if defined?(@invitation_url)
