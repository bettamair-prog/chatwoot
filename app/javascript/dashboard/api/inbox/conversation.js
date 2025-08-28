/* global axios */
import ApiClient from '../ApiClient';

class ConversationApi extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  get({
    inboxId,
    status,
    assigneeType,
    page,
    labels,
    teamId,
    conversationType,
    sortBy,
    updatedWithin,
  }) {
    return axios.get(this.url, {
      params: {
        inbox_id: inboxId,
        team_id: teamId,
        status,
        assignee_type: assigneeType,
        page,
        labels,
        conversation_type: conversationType,
        sort_by: sortBy,
        updated_within: updatedWithin,
      },
    });
  }

  filter(payload) {
    return axios.post(`${this.url}/filter`, payload.queryData, {
      params: {
        page: payload.page,
      },
    });
  }

  search({ q }) {
    return axios.get(`${this.url}/search`, {
      params: {
        q,
        page: 1,
      },
    });
  }

  toggleStatus({ conversationId, status, snoozedUntil = null }) {
    return axios.post(`${this.url}/${conversationId}/toggle_status`, {
      status,
      snoozed_until: snoozedUntil,
    });
  }

  togglePriority({ conversationId, priority }) {
    return axios.post(`${this.url}/${conversationId}/toggle_priority`, {
      priority,
    });
  }

  assignAgent({ conversationId, agentId }) {
    return axios.post(
      `${this.url}/${conversationId}/assignments?assignee_id=${agentId}`,
      {}
    );
  }

  assignTeam({ conversationId, teamId }) {
    const params = { team_id: teamId };
    return axios.post(`${this.url}/${conversationId}/assignments`, params);
  }

  markMessageRead({ id }) {
    return axios.post(`${this.url}/${id}/update_last_seen`);
  }

  markMessagesUnread({ id }) {
    return axios.post(`${this.url}/${id}/unread`);
  }

  toggleTyping({ conversationId, status, isPrivate }) {
    return axios.post(`${this.url}/${conversationId}/toggle_typing_status`, {
      typing_status: status,
      is_private: isPrivate,
    });
  }

  mute(conversationId) {
    console.log('🔇 ConversationApi.mute called:', { conversationId });
    console.log('🔇 ConversationApi.mute URL:', `${this.url}/${conversationId}/mute`);
    return axios.post(`${this.url}/${conversationId}/mute`);
  }

  unmute(conversationId) {
    return axios.post(`${this.url}/${conversationId}/unmute`);
  }

  toggleAutoTranslate({ conversationId, autoTranslateEnabled }) {
    return axios.post(`${this.url}/${conversationId}/toggle_auto_translate`, {
      auto_translate_enabled: autoTranslateEnabled,
    });
  }

  meta({ inboxId, status, assigneeType, labels, teamId, conversationType }) {
    return axios.get(`${this.url}/meta`, {
      params: {
        inbox_id: inboxId,
        status,
        assignee_type: assigneeType,
        labels,
        team_id: teamId,
        conversation_type: conversationType,
      },
    });
  }

  sendEmailTranscript({ conversationId, email }) {
    return axios.post(`${this.url}/${conversationId}/transcript`, { email });
  }

  updateCustomAttributes({ conversationId, customAttributes }) {
    return axios.post(`${this.url}/${conversationId}/custom_attributes`, {
      custom_attributes: customAttributes,
    });
  }

  fetchParticipants(conversationId) {
    return axios.get(`${this.url}/${conversationId}/participants`);
  }

  updateParticipants({ conversationId, userIds }) {
    return axios.patch(`${this.url}/${conversationId}/participants`, {
      user_ids: userIds,
    });
  }

  getAllAttachments(conversationId) {
    return axios.get(`${this.url}/${conversationId}/attachments`);
  }

  getInboxAssistant(conversationId) {
    return axios.get(`${this.url}/${conversationId}/inbox_assistant`);
  }

  delete(conversationId) {
    return axios.delete(`${this.url}/${conversationId}`);
  }

  setPreferredInbox(conversationId, preferredInboxId) {
    console.log('🌐 ConversationApi.setPreferredInbox called:', { conversationId, preferredInboxId });
    const url = `${this.url}/${conversationId}/set_preferred_inbox`;
    const data = { preferred_inbox_id: preferredInboxId };
    console.log('🌐 ConversationApi.setPreferredInbox URL:', url);
    console.log('🌐 ConversationApi.setPreferredInbox data:', data);
    
    return axios.patch(url, data)
      .then(response => {
        console.log('🌐 ConversationApi.setPreferredInbox SUCCESS:', response);
        console.log('🌐 ConversationApi.setPreferredInbox response.data:', response.data);
        console.log('🌐 ConversationApi.setPreferredInbox response.status:', response.status);
        return response;
      })
      .catch(error => {
        console.error('🌐 ConversationApi.setPreferredInbox ERROR:', error);
        console.error('🌐 ConversationApi.setPreferredInbox error.response:', error.response);
        console.error('🌐 ConversationApi.setPreferredInbox error.response.status:', error.response?.status);
        console.error('🌐 ConversationApi.setPreferredInbox error.response.data:', error.response?.data);
        throw error;
      });
  }
}

export default new ConversationApi();
