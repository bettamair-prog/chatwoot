<script>
import { ref, computed } from 'vue';
import NextButton from 'dashboard/components-next/button/Button.vue';

export default {
  name: 'VoiceRecorderButton',
  components: { NextButton },
  emits: ['transcriptionComplete'],
  setup(_, { emit }) {
    const isRecording = ref(false);
    const isProcessing = ref(false);
    const mediaRecorder = ref(null);
    const audioChunks = ref([]);

    const currentState = computed(() => {
      if (isProcessing.value) return 'processing';
      if (isRecording.value) return 'recording';
      return 'idle';
    });

    const buttonIcon = computed(() => {
      switch (currentState.value) {
        case 'recording': return 'i-ph-stop-circle';
        case 'processing': return 'i-ph-spinner';
        default: return 'i-ph-microphone';
      }
    });

    const buttonLabel = computed(() => {
      switch (currentState.value) {
        case 'recording': return 'Recording...';
        case 'processing': return 'Processing...';
        default: return 'Voice';
      }
    });

    const startRecording = async () => {
      try {
        const stream = await navigator.mediaDevices.getUserMedia({ 
          audio: {
            echoCancellation: true,
            noiseSuppression: true,
            sampleRate: 44100
          } 
        });
        
        audioChunks.value = [];
        
        // Try to record directly in WAV format, fallback to WebM if not supported
        let mimeType = 'audio/wav';
        if (!MediaRecorder.isTypeSupported(mimeType)) {
          mimeType = 'audio/webm;codecs=opus';
        }
        
        mediaRecorder.value = new MediaRecorder(stream, { mimeType });

        mediaRecorder.value.ondataavailable = (event) => {
          if (event.data.size > 0) {
            audioChunks.value.push(event.data);
          }
        };

        mediaRecorder.value.onstop = () => {
          stream.getTracks().forEach(track => track.stop());
          processRecording();
        };

        mediaRecorder.value.start();
        isRecording.value = true;
        console.log('🎤 Started recording');
      } catch (error) {
        console.error('Error starting recording:', error);
        alert('Unable to access microphone. Please check permissions.');
      }
    };

    const stopRecording = () => {
      if (mediaRecorder.value && isRecording.value) {
        mediaRecorder.value.stop();
        isRecording.value = false;
        console.log('🛑 Stopped recording');
      }
    };

    const processRecording = async () => {
      if (audioChunks.value.length === 0) {
        console.warn('No audio data to process');
        return;
      }

      isProcessing.value = true;
      console.log('🔄 Processing audio...');

      try {
        const audioBlob = new Blob(audioChunks.value, { type: mediaRecorder.value.mimeType });
        console.log(`📁 Audio blob size: ${audioBlob.size} bytes, type: ${mediaRecorder.value.mimeType}`);

        let finalBlob = audioBlob;
        let fileName = `voice-${Date.now()}`;
        
        // Only convert if not already WAV
        if (mediaRecorder.value.mimeType.includes('wav')) {
          fileName += '.wav';
          finalBlob = audioBlob; // Already WAV, no conversion needed
        } else {
          // Convert WebM to WAV for better LLM compatibility
          console.log('🔄 Converting WebM to WAV...');
          const { convertAudio } = await import('dashboard/components/widgets/WootWriter/utils/mp3ConversionUtils');
          finalBlob = await convertAudio(audioBlob, 'audio/wav');
          fileName += '.wav';
        }

        // Import Langflow API dynamically
        const LangflowApi = await import('dashboard/api/langflow');
        const response = await LangflowApi.default.transcribeAudio(finalBlob, fileName);
        
        if (response.data.success && response.data.text) {
          console.log('✅ Transcription successful:', response.data.text);
          emit('transcriptionComplete', response.data.text);
        } else {
          console.error('❌ Transcription failed:', response.data.error);
          alert('Transcription failed: ' + (response.data.error || 'Unknown error'));
        }
      } catch (error) {
        console.error('💥 Error during transcription:', error);
        alert('Error during transcription: ' + error.message);
      } finally {
        isProcessing.value = false;
        audioChunks.value = [];
      }
    };

    const cancelRecording = () => {
      if (mediaRecorder.value && isRecording.value) {
        mediaRecorder.value.stop();
        isRecording.value = false;
        audioChunks.value = [];
        console.log('❌ Recording cancelled');
      }
    };

    const handleButtonClick = () => {
      if (currentState.value === 'idle') {
        startRecording();
      } else if (currentState.value === 'recording') {
        stopRecording();
      }
      // If processing, do nothing (button disabled)
    };

    return {
      isRecording,
      isProcessing,
      currentState,
      buttonIcon,
      buttonLabel,
      handleButtonClick,
      cancelRecording
    };
  }
};
</script>

<template>
  <div class="voice-recorder-container">
    <!-- Main microphone button -->
    <NextButton
      v-if="currentState === 'idle'"
      :icon="buttonIcon"
      :label="buttonLabel"
      slate
      faded
      sm
      @click="handleButtonClick"
    />
    
    <!-- Recording controls -->
    <div v-else-if="currentState === 'recording'" class="recording-controls">
      <NextButton
        icon="i-ph-check-circle"
        label="Send"
        green
        sm
        @click="handleButtonClick"
      />
      <NextButton
        icon="i-ph-x-circle"
        label="Cancel"
        red
        faded
        sm
        @click="cancelRecording"
      />
    </div>
    
    <!-- Processing state -->
    <NextButton
      v-else-if="currentState === 'processing'"
      :icon="buttonIcon"
      :label="buttonLabel"
      slate
      disabled
      sm
    />
  </div>
</template>

<style lang="scss" scoped>
.voice-recorder-container {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}

.recording-controls {
  display: flex;
  align-items: center;
  gap: 0.25rem;
}
</style>
