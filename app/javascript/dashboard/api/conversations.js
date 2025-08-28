/* global axios */
import ApiClient from './ApiClient';

class ConversationApi extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  getLabels(conversationID) {
    return axios.get(`${this.url}/${conversationID}/labels`);
  }

  updateLabels(conversationID, labels) {
    return axios.post(`${this.url}/${conversationID}/labels`, { labels });
  }

  setPreferredInbox(conversationId, preferredInboxId) {
    console.log('🌐 ConversationApi.setPreferredInbox called:', { conversationId, preferredInboxId });
    const url = `${this.url}/${conversationId}/set_preferred_inbox`;
    const data = { preferred_inbox_id: preferredInboxId };
    console.log('🌐 ConversationApi.setPreferredInbox URL:', url);
    console.log('🌐 ConversationApi.setPreferredInbox data:', data);
    return axios.patch(url, data);
  }
}

export default new ConversationApi();
