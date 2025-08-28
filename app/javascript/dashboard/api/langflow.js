/* global axios */
import ApiClient from './ApiClient';

class LangflowApi extends ApiClient {
  constructor() {
    // Use the same base as MessageApi
    super('conversations', { accountScoped: true });
  }

  // POST /conversations/:conversationId/messages/:messageId/execute_langflow
  translateMessage({ conversationId, messageId, targetLanguage = 'ru' }) {
    return axios.post(
      `${this.url}/${conversationId}/messages/${messageId}/execute_langflow`,
      { target_language: targetLanguage }
    );
  }

  // POST /integrations/langflow/transcribe_audio - endpoint для распознавания речи
  transcribeAudio(audioBlob, fileName = null) {
    const formData = new FormData();
    
    // Use provided fileName or generate a unique one with WAV extension
    const finalFileName = fileName || `audio-${Date.now()}.wav`;
    formData.append('audio', audioBlob, finalFileName);

    return axios.post(
      `/api/v1/accounts/${this.accountIdFromRoute}/integrations/langflow/transcribe_audio`,
      formData,
      {
        headers: {
          'Content-Type': 'multipart/form-data',
        },
        timeout: 60000, // 60 seconds timeout for audio processing
      }
    );
  }

  // POST /integrations/langflow/execute - endpoint для выполнения операций с любым hook по endpoint_type
  executeHook({ hookId, text, targetLanguage = 'ru', endpointType = null }) {
    return axios.post(
      `/api/v1/accounts/${this.accountIdFromRoute}/integrations/langflow/execute`,
      { 
        text: text,
        target_language: targetLanguage,
        endpoint_type: endpointType
      }
    );
  }

  // Алиас для обратной совместимости
  translateText({ hookId, text, targetLanguage = 'ru', endpointType = null }) {
    return this.executeHook({ hookId, text, targetLanguage, endpointType });
  }
}

export default new LangflowApi();
