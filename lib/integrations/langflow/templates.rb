require 'securerandom'
require 'json'
require 'base64'

module Integrations
  module Langflow
    module Templates
      module_function

      # Build the request body for Langflow "run" endpoint for simple text translation flows
      # Shape based on example:
      # {
      #   output_type: 'text',
      #   input_type: 'text',
      #   input_value: 'Hola...?',
      #   session_id: '...'
      # }
      def build_text_request(message_content, session_id: nil)
        {
          output_type: 'text',
          input_type: 'text',
          input_value: message_content.to_s,
          session_id: session_id || "chatwoot-#{SecureRandom.uuid}"
        }
      end

      # Build the request body for Langflow audio transcription (voice-to-text)
      def build_audio_request(audio_file, session_id: nil)
        # Convert audio file to base64 for transmission
        audio_data = Base64.strict_encode64(audio_file.read)
        audio_file.rewind # Reset file pointer
        
        {
          output_type: 'text',
          input_type: 'audio',
          input_value: audio_data,
          session_id: session_id || "chatwoot-audio-#{SecureRandom.uuid}",
          metadata: {
            filename: audio_file.original_filename || 'audio.webm',
            content_type: audio_file.content_type || 'audio/webm',
            size: audio_file.size
          }
        }
      end

      # Build the request body for Langflow with uploaded file_path (two-step process)
      def build_filename_request(file_path, component_id: 'CustomComponent-O0gTH', session_id: nil)
        {
          output_type: 'text',
          input_type: 'text',
          input_value: '',
          tweaks: {
            component_id => {
              file: file_path
            }
          },
          session_id: session_id || "chatwoot-audio-#{SecureRandom.uuid}"
        }
      end

      # Extract translated text from Langflow response.
      # Primary path (as per provided response):
      # outputs[0].outputs[0].results.text.data.text
      # Fallback path observed in some builds:
      # outputs[0].outputs[0].outputs.text.message
      def extract_text_from_response(response_hash)
        return if response_hash.nil?

  primary = response_hash.dig('outputs', 0, 'outputs', 0, 'results', 'text', 'data', 'text')
  return primary if primary.is_a?(String) && !primary.empty?

  alt = response_hash.dig('outputs', 0, 'outputs', 0, 'outputs', 'text', 'message')
  return alt if alt.is_a?(String) && !alt.empty?

        # Another observed variant via messages array
        via_messages = response_hash.dig('outputs', 0, 'outputs', 0, 'messages')
        if via_messages.is_a?(Array)
          msg = via_messages.find { |m| m.is_a?(Hash) && m['type'] == 'text' && m['message'].is_a?(String) && !m['message'].empty? }
          return msg['message'] if msg
        end

        nil
      end
    end
  end
end
