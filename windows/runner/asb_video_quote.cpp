#include "asb_video_quote.h"

#include <flutter/standard_method_codec.h>
#include <codecapi.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfplay.h>
#include <mfreadwrite.h>
#include <shlwapi.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

namespace {

std::wstring Utf8ToWide(const std::string& input) {
  if (input.empty()) return L"";
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, input.c_str(), static_cast<int>(input.size()), nullptr, 0);
  if (needed <= 0) return L"";
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, input.c_str(), static_cast<int>(input.size()),
                      out.data(), needed);
  return out;
}

template <typename T>
void SafeRelease(T** ptr) {
  if (ptr && *ptr) {
    (*ptr)->Release();
    *ptr = nullptr;
  }
}

std::string GetStringArg(const flutter::EncodableMap* args, const char* key) {
  if (!args) return "";
  auto it = args->find(flutter::EncodableValue(key));
  if (it == args->end()) return "";
  if (const auto* s = std::get_if<std::string>(&it->second)) return *s;
  return "";
}

int64_t GetIntArg(const flutter::EncodableMap* args, const char* key,
                  int64_t fallback) {
  if (!args) return fallback;
  auto it = args->find(flutter::EncodableValue(key));
  if (it == args->end()) return fallback;
  if (const auto* v32 = std::get_if<int32_t>(&it->second)) return *v32;
  if (const auto* v64 = std::get_if<int64_t>(&it->second)) return *v64;
  if (const auto* vd = std::get_if<double>(&it->second)) {
    return static_cast<int64_t>(*vd);
  }
  return fallback;
}

double GetDoubleArg(const flutter::EncodableMap* args, const char* key,
                    double fallback) {
  if (!args) return fallback;
  auto it = args->find(flutter::EncodableValue(key));
  if (it == args->end()) return fallback;
  if (const auto* vd = std::get_if<double>(&it->second)) return *vd;
  if (const auto* v32 = std::get_if<int32_t>(&it->second)) return *v32;
  if (const auto* v64 = std::get_if<int64_t>(&it->second)) {
    return static_cast<double>(*v64);
  }
  return fallback;
}

bool GetBoolArg(const flutter::EncodableMap* args, const char* key,
                bool fallback) {
  if (!args) return fallback;
  auto it = args->find(flutter::EncodableValue(key));
  if (it == args->end()) return fallback;
  if (const auto* vb = std::get_if<bool>(&it->second)) return *vb;
  return fallback;
}

class AsbMfpCallback : public IMFPMediaPlayerCallback {
 public:
  AsbMfpCallback() : ref_count_(1) {}
  virtual ~AsbMfpCallback() = default;

  void SetPlayer(IMFPMediaPlayer* player) { player_ = player; }
  void Configure(bool loop, float volume, int64_t start_pos_ms) {
    loop_.store(loop);
    volume_.store(std::clamp(volume, 0.0f, 1.0f));
    start_pos_hns_.store(std::max<int64_t>(0, start_pos_ms) * 10000);
  }

  STDMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (!ppv) return E_POINTER;
    if (riid == __uuidof(IUnknown) ||
        riid == __uuidof(IMFPMediaPlayerCallback)) {
      *ppv = static_cast<IMFPMediaPlayerCallback*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  STDMETHODIMP_(ULONG) AddRef() override { return ++ref_count_; }
  STDMETHODIMP_(ULONG) Release() override {
    const ULONG c = --ref_count_;
    if (c == 0) delete this;
    return c;
  }

  void STDMETHODCALLTYPE OnMediaPlayerEvent(MFP_EVENT_HEADER* header) override {
    if (!header || !player_) return;
    if (header->eEventType == MFP_EVENT_TYPE_MEDIAITEM_SET) {
      player_->SetVolume(volume_.load());
      const int64_t start_hns = start_pos_hns_.load();
      if (start_hns > 0) {
        PROPVARIANT var{};
        var.vt = VT_I8;
        var.hVal.QuadPart = start_hns;
        player_->SetPosition(MFP_POSITIONTYPE_100NS, &var);
      }
      player_->Play();
    } else if (header->eEventType == MFP_EVENT_TYPE_PLAYBACK_ENDED) {
      if (loop_.load()) {
        PROPVARIANT var{};
        var.vt = VT_I8;
        var.hVal.QuadPart = 0;
        player_->SetPosition(MFP_POSITIONTYPE_100NS, &var);
        player_->Play();
      }
    }
  }

 private:
  std::atomic<ULONG> ref_count_;
  IMFPMediaPlayer* player_ = nullptr;
  std::atomic<bool> loop_{true};
  std::atomic<float> volume_{0.85f};
  std::atomic<int64_t> start_pos_hns_{0};
};

}  // namespace

struct AsbVideoQuoteBridge::Impl {
  // Audio preview state (UI thread)
  IMFPMediaPlayer* preview_player = nullptr;
  AsbMfpCallback* preview_callback = nullptr;

  // Encoder worker state (single dedicated thread)
  std::mutex enc_mutex;
  bool enc_active = false;
  bool enc_mf_started = false;
  IMFSinkWriter* sink_writer = nullptr;
  DWORD video_stream_idx = 0;
  DWORD audio_stream_idx = 0;
  bool has_audio_stream = false;
  int width = 720;
  int height = 1280;
  int fps = 30;
  int64_t duration_hns = 0;
  std::string output_path;
  std::wstring audio_path_w;

  void StopPreview() {
    if (preview_player) {
      preview_player->Stop();
      preview_player->Shutdown();
      SafeRelease(&preview_player);
    }
    if (preview_callback) {
      preview_callback->SetPlayer(nullptr);
      SafeRelease(&preview_callback);
    }
  }

  HRESULT StartPreview(const std::wstring& path_w, int64_t pos_ms, bool loop,
                       float volume) {
    StopPreview();
    preview_callback = new AsbMfpCallback();
    preview_callback->Configure(loop, volume, pos_ms);
    HRESULT hr = MFPCreateMediaPlayer(
        path_w.c_str(), FALSE, 0, preview_callback, nullptr, &preview_player);
    if (FAILED(hr)) {
      StopPreview();
      return hr;
    }
    preview_callback->SetPlayer(preview_player);
    return S_OK;
  }

  void CancelEncoderLocked(bool delete_file) {
    if (sink_writer) {
      SafeRelease(&sink_writer);
    }
    if (delete_file && !output_path.empty()) {
      const std::wstring out_w = Utf8ToWide(output_path);
      if (!out_w.empty()) {
        ::DeleteFileW(out_w.c_str());
      }
    }
    enc_active = false;
    has_audio_stream = false;
    output_path.clear();
    audio_path_w.clear();
  }

  HRESULT StartEncoder(const std::string& out_path, int w, int h, int f,
                       int bitrate, int64_t dur_ms,
                       const std::string& audio_path) {
    std::lock_guard<std::mutex> lock(enc_mutex);
    CancelEncoderLocked(true);

    if (!enc_mf_started) {
      HRESULT mf_hr = MFStartup(MF_VERSION);
      if (FAILED(mf_hr)) return mf_hr;
      enc_mf_started = true;
    }

    width = w;
    height = h;
    fps = f;
    duration_hns = dur_ms * 10000;
    output_path = out_path;
    audio_path_w = Utf8ToWide(audio_path);
    has_audio_stream = false;

    const std::wstring out_w = Utf8ToWide(out_path);
    ::DeleteFileW(out_w.c_str());

    IMFAttributes* attrs = nullptr;
    HRESULT hr = MFCreateAttributes(&attrs, 2);
    if (SUCCEEDED(hr)) {
      attrs->SetUINT32(MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS, TRUE);
      attrs->SetUINT32(MF_SINK_WRITER_DISABLE_THROTTLING, TRUE);
    }

    hr = MFCreateSinkWriterFromURL(out_w.c_str(), nullptr, attrs, &sink_writer);
    SafeRelease(&attrs);
    if (FAILED(hr)) {
      CancelEncoderLocked(true);
      return hr;
    }

    // Video output: H.264 Main profile
    IMFMediaType* v_out = nullptr;
    hr = MFCreateMediaType(&v_out);
    if (SUCCEEDED(hr)) {
      v_out->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
      v_out->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_H264);
      v_out->SetUINT32(MF_MT_AVG_BITRATE, static_cast<UINT32>(bitrate));
      v_out->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive);
      MFSetAttributeSize(v_out, MF_MT_FRAME_SIZE, w, h);
      MFSetAttributeRatio(v_out, MF_MT_FRAME_RATE, f, 1);
      MFSetAttributeRatio(v_out, MF_MT_PIXEL_ASPECT_RATIO, 1, 1);
      v_out->SetUINT32(MF_MT_MPEG2_PROFILE, eAVEncH264VProfile_Main);
      hr = sink_writer->AddStream(v_out, &video_stream_idx);
    }
    SafeRelease(&v_out);
    if (FAILED(hr)) {
      CancelEncoderLocked(true);
      return hr;
    }

    // Video input: top-down RGB32 (BGRA byte order, positive stride)
    IMFMediaType* v_in = nullptr;
    hr = MFCreateMediaType(&v_in);
    if (SUCCEEDED(hr)) {
      v_in->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
      v_in->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_RGB32);
      v_in->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive);
      v_in->SetUINT32(MF_MT_DEFAULT_STRIDE, static_cast<UINT32>(w * 4));
      MFSetAttributeSize(v_in, MF_MT_FRAME_SIZE, w, h);
      MFSetAttributeRatio(v_in, MF_MT_FRAME_RATE, f, 1);
      MFSetAttributeRatio(v_in, MF_MT_PIXEL_ASPECT_RATIO, 1, 1);
      hr = sink_writer->SetInputMediaType(video_stream_idx, v_in, nullptr);
    }
    SafeRelease(&v_in);
    if (FAILED(hr)) {
      CancelEncoderLocked(true);
      return hr;
    }

    // Optional AAC audio output (44.1kHz stereo 96kbps) fed from 16-bit PCM
    if (!audio_path_w.empty() && ::GetFileAttributesW(audio_path_w.c_str()) != INVALID_FILE_ATTRIBUTES) {
      constexpr UINT32 kSr = 44100;
      constexpr UINT32 kCh = 2;
      constexpr UINT32 kBits = 16;
      constexpr UINT32 kBlockAlign = kCh * (kBits / 8);

      IMFMediaType* a_out = nullptr;
      IMFMediaType* a_in = nullptr;
      HRESULT a_hr = MFCreateMediaType(&a_out);
      if (SUCCEEDED(a_hr)) {
        a_out->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
        a_out->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_AAC);
        a_out->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, kSr);
        a_out->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, kCh);
        a_out->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, kBits);
        a_out->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, 12000);
        a_hr = sink_writer->AddStream(a_out, &audio_stream_idx);
      }
      if (SUCCEEDED(a_hr)) {
        a_hr = MFCreateMediaType(&a_in);
      }
      if (SUCCEEDED(a_hr)) {
        a_in->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
        a_in->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
        a_in->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, kSr);
        a_in->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, kCh);
        a_in->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, kBits);
        a_in->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, kBlockAlign);
        a_in->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, kSr * kBlockAlign);
        a_hr = sink_writer->SetInputMediaType(audio_stream_idx, a_in, nullptr);
      }
      SafeRelease(&a_out);
      SafeRelease(&a_in);
      has_audio_stream = SUCCEEDED(a_hr);
    }

    hr = sink_writer->BeginWriting();
    if (FAILED(hr)) {
      CancelEncoderLocked(true);
      return hr;
    }

    enc_active = true;
    return S_OK;
  }

  HRESULT AddFrame(const std::vector<uint8_t>& rgba, int64_t pts_us) {
    std::lock_guard<std::mutex> lock(enc_mutex);
    if (!enc_active || !sink_writer) return E_UNEXPECTED;

    const size_t stride = static_cast<size_t>(width) * 4;
    const size_t frame_bytes = stride * static_cast<size_t>(height);
    if (rgba.size() < frame_bytes) return E_INVALIDARG;

    IMFMediaBuffer* buffer = nullptr;
    HRESULT hr = MFCreateMemoryBuffer(static_cast<DWORD>(frame_bytes), &buffer);
    if (FAILED(hr)) return hr;

    BYTE* dst = nullptr;
    hr = buffer->Lock(&dst, nullptr, nullptr);
    if (SUCCEEDED(hr) && dst) {
      const uint8_t* src = rgba.data();
      for (size_t i = 0; i < frame_bytes; i += 4) {
        dst[i + 0] = src[i + 2];  // B
        dst[i + 1] = src[i + 1];  // G
        dst[i + 2] = src[i + 0];  // R
        dst[i + 3] = 255;         // A
      }
      buffer->Unlock();
      buffer->SetCurrentLength(static_cast<DWORD>(frame_bytes));
    } else {
      SafeRelease(&buffer);
      return hr;
    }

    IMFSample* sample = nullptr;
    hr = MFCreateSample(&sample);
    if (SUCCEEDED(hr)) {
      sample->AddBuffer(buffer);
      sample->SetSampleTime(pts_us * 10);
      sample->SetSampleDuration(10000000 / std::max(1, fps));
      hr = sink_writer->WriteSample(video_stream_idx, sample);
    }
    SafeRelease(&sample);
    SafeRelease(&buffer);
    return hr;
  }

  void WriteAudioPcmLoopLocked() {
    if (!has_audio_stream || !sink_writer || audio_path_w.empty()) return;
    constexpr UINT32 kSr = 44100;
    constexpr UINT32 kCh = 2;
    constexpr UINT32 kFrameBytes = kCh * 2;  // 16-bit stereo = 4 bytes/frame
    const int64_t total_frames =
        static_cast<int64_t>((duration_hns / 10000000.0) * kSr);
    const int64_t fade_in_frames = static_cast<int64_t>(0.25 * kSr);
    const int64_t fade_out_frames =
        std::min<int64_t>(static_cast<int64_t>(1.8 * kSr), total_frames / 4);

    IMFSourceReader* reader = nullptr;
    HRESULT hr =
        MFCreateSourceReaderFromURL(audio_path_w.c_str(), nullptr, &reader);
    if (FAILED(hr) || !reader) return;

    constexpr DWORD kAllStreams = static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS);
    constexpr DWORD kFirstAudioStream =
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);

    reader->SetStreamSelection(kAllStreams, FALSE);
    reader->SetStreamSelection(kFirstAudioStream, TRUE);

    IMFMediaType* pcm_type = nullptr;
    hr = MFCreateMediaType(&pcm_type);
    if (SUCCEEDED(hr)) {
      pcm_type->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
      pcm_type->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
      pcm_type->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, kSr);
      pcm_type->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, kCh);
      pcm_type->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16);
      pcm_type->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, kFrameBytes);
      pcm_type->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, kSr * kFrameBytes);
      hr = reader->SetCurrentMediaType(kFirstAudioStream, nullptr, pcm_type);
    }
    SafeRelease(&pcm_type);
    if (FAILED(hr)) {
      SafeRelease(&reader);
      return;
    }

    int64_t written_frames = 0;
    int loops = 0;
    while (written_frames < total_frames && loops < 30) {
      DWORD stream_idx = 0;
      DWORD flags = 0;
      LONGLONG ts = 0;
      IMFSample* src_sample = nullptr;
      hr = reader->ReadSample(kFirstAudioStream, 0, &stream_idx, &flags, &ts,
                              &src_sample);
      if (FAILED(hr)) {
        SafeRelease(&src_sample);
        break;
      }
      if (flags & MF_SOURCE_READERF_ENDOFSTREAM) {
        SafeRelease(&src_sample);
        loops++;
        PROPVARIANT zero{};
        zero.vt = VT_I8;
        zero.hVal.QuadPart = 0;
        reader->SetCurrentPosition(GUID_NULL, zero);
        continue;
      }
      if (!src_sample) continue;

      IMFMediaBuffer* src_buf = nullptr;
      if (SUCCEEDED(src_sample->ConvertToContiguousBuffer(&src_buf)) &&
          src_buf) {
        BYTE* raw = nullptr;
        DWORD raw_len = 0;
        if (SUCCEEDED(src_buf->Lock(&raw, nullptr, &raw_len)) && raw &&
            raw_len >= kFrameBytes) {
          const int64_t avail_frames = raw_len / kFrameBytes;
          const int64_t take_frames =
              std::min(avail_frames, total_frames - written_frames);
          const DWORD out_bytes = static_cast<DWORD>(take_frames * kFrameBytes);

          IMFMediaBuffer* out_buf = nullptr;
          if (SUCCEEDED(MFCreateMemoryBuffer(out_bytes, &out_buf)) && out_buf) {
            BYTE* out_ptr = nullptr;
            if (SUCCEEDED(out_buf->Lock(&out_ptr, nullptr, nullptr)) &&
                out_ptr) {
              const auto* s16_in = reinterpret_cast<const int16_t*>(raw);
              auto* s16_out = reinterpret_cast<int16_t*>(out_ptr);
              for (int64_t f = 0; f < take_frames; ++f) {
                const int64_t gpos = written_frames + f;
                double gain = 0.92;
                if (fade_in_frames > 0 && gpos < fade_in_frames) {
                  gain *= static_cast<double>(gpos) /
                          static_cast<double>(fade_in_frames);
                }
                const int64_t rem = total_frames - gpos;
                if (fade_out_frames > 0 && rem < fade_out_frames) {
                  gain *= std::max(0.0, static_cast<double>(rem) /
                                            static_cast<double>(fade_out_frames));
                }
                for (UINT32 c = 0; c < kCh; ++c) {
                  const int32_t v = static_cast<int32_t>(
                      std::lround(s16_in[f * kCh + c] * gain));
                  s16_out[f * kCh + c] =
                      static_cast<int16_t>(std::clamp(v, -32768, 32767));
                }
              }
              out_buf->Unlock();
              out_buf->SetCurrentLength(out_bytes);

              IMFSample* out_sample = nullptr;
              if (SUCCEEDED(MFCreateSample(&out_sample)) && out_sample) {
                out_sample->AddBuffer(out_buf);
                const LONGLONG pts_hns = (written_frames * 10000000LL) / kSr;
                const LONGLONG dur_hns = (take_frames * 10000000LL) / kSr;
                out_sample->SetSampleTime(pts_hns);
                out_sample->SetSampleDuration(dur_hns);
                sink_writer->WriteSample(audio_stream_idx, out_sample);
                SafeRelease(&out_sample);
              }
            }
            SafeRelease(&out_buf);
          }
          written_frames += take_frames;
          src_buf->Unlock();
        }
        SafeRelease(&src_buf);
      }
      SafeRelease(&src_sample);
    }

    SafeRelease(&reader);
  }

  HRESULT FinishEncoder(std::string* out_path) {
    std::lock_guard<std::mutex> lock(enc_mutex);
    if (!enc_active || !sink_writer) return E_UNEXPECTED;
    WriteAudioPcmLoopLocked();
    HRESULT hr = sink_writer->Finalize();
    const std::string finished = output_path;
    SafeRelease(&sink_writer);
    enc_active = false;
    has_audio_stream = false;
    output_path.clear();
    audio_path_w.clear();
    if (SUCCEEDED(hr) && out_path) {
      *out_path = finished;
    }
    return hr;
  }

  void Shutdown() {
    StopPreview();
    std::lock_guard<std::mutex> lock(enc_mutex);
    CancelEncoderLocked(true);
    if (enc_mf_started) {
      MFShutdown();
      enc_mf_started = false;
    }
  }
};

AsbVideoQuoteBridge::AsbVideoQuoteBridge(HWND hwnd,
                                         flutter::BinaryMessenger* messenger)
    : hwnd_(hwnd), impl_(std::make_unique<Impl>()) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "ir.asbpub.app/video_quote",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments());
        const auto& method = call.method_name();

        if (method == "audioPlay") {
          const std::string path = GetStringArg(args, "path");
          const int64_t pos_ms = GetIntArg(args, "positionMs", 0);
          const bool loop = GetBoolArg(args, "loop", true);
          const float volume =
              static_cast<float>(GetDoubleArg(args, "volume", 0.85));
          if (path.empty()) {
            result->Error("INVALID_ARGS", "Missing audio path");
            return;
          }
          HRESULT hr =
              impl_->StartPreview(Utf8ToWide(path), pos_ms, loop, volume);
          if (SUCCEEDED(hr)) {
            result->Success();
          } else {
            result->Error("AUDIO_PLAY_FAILED", "IMFPMediaPlayer failed");
          }
          return;
        }
        if (method == "audioPause") {
          if (impl_->preview_player) {
            impl_->preview_player->Pause();
          }
          result->Success();
          return;
        }
        if (method == "audioStop") {
          impl_->StopPreview();
          result->Success();
          return;
        }
        if (method == "encoderStart") {
          const std::string out_path = GetStringArg(args, "outputPath");
          const int w = static_cast<int>(GetIntArg(args, "width", 720));
          const int h = static_cast<int>(GetIntArg(args, "height", 1280));
          const int f =
              std::clamp<int>(static_cast<int>(GetIntArg(args, "fps", 30)), 1, 60);
          const int bitrate = std::max<int>(
              500000, static_cast<int>(GetIntArg(args, "bitrate", 4000000)));
          const int64_t dur_ms =
              std::max<int64_t>(500, GetIntArg(args, "durationMs", 12000));
          const std::string audio_path = GetStringArg(args, "audioPath");
          if (out_path.empty()) {
            result->Error("INVALID_ARGS", "Missing outputPath");
            return;
          }
          auto shared_res = std::shared_ptr<
              flutter::MethodResult<flutter::EncodableValue>>(
              std::move(result));
          std::thread([this, shared_res, out_path, w, h, f, bitrate, dur_ms,
                       audio_path]() {
            const HRESULT hr = impl_->StartEncoder(out_path, w, h, f, bitrate,
                                                   dur_ms, audio_path);
            PostToUi([shared_res, hr]() {
              if (SUCCEEDED(hr)) {
                shared_res->Success();
              } else {
                shared_res->Error("ENCODER_START_FAILED",
                                  "Media Foundation SinkWriter start failed");
              }
            });
          }).detach();
          return;
        }
        if (method == "encoderAddFrame") {
          const std::vector<uint8_t>* rgba_ptr = nullptr;
          if (args) {
            auto it = args->find(flutter::EncodableValue("rgba"));
            if (it != args->end()) {
              rgba_ptr = std::get_if<std::vector<uint8_t>>(&it->second);
            }
          }
          if (!rgba_ptr || rgba_ptr->empty()) {
            result->Error("INVALID_FRAME", "Missing RGBA bytes");
            return;
          }
          std::vector<uint8_t> rgba_copy(*rgba_ptr);
          const int64_t pts_us = GetIntArg(args, "ptsUs", 0);
          auto shared_res = std::shared_ptr<
              flutter::MethodResult<flutter::EncodableValue>>(
              std::move(result));
          std::thread([this, shared_res, rgba = std::move(rgba_copy),
                       pts_us]() {
            const HRESULT hr = impl_->AddFrame(rgba, pts_us);
            PostToUi([shared_res, hr]() {
              if (SUCCEEDED(hr)) {
                shared_res->Success();
              } else {
                shared_res->Error("ENCODER_FRAME_FAILED",
                                  "Failed to write video frame");
              }
            });
          }).detach();
          return;
        }
        if (method == "encoderFinish") {
          auto shared_res = std::shared_ptr<
              flutter::MethodResult<flutter::EncodableValue>>(
              std::move(result));
          std::thread([this, shared_res]() {
            std::string finished_path;
            const HRESULT hr = impl_->FinishEncoder(&finished_path);
            PostToUi([shared_res, hr, finished_path]() {
              if (SUCCEEDED(hr)) {
                shared_res->Success(flutter::EncodableValue(finished_path));
              } else {
                shared_res->Error("ENCODER_FINISH_FAILED",
                                  "Failed to finalize MP4");
              }
            });
          }).detach();
          return;
        }
        if (method == "encoderCancel") {
          std::lock_guard<std::mutex> lock(impl_->enc_mutex);
          impl_->CancelEncoderLocked(true);
          result->Success();
          return;
        }
        if (method == "saveVideoToGallery") {
          result->Success(flutter::EncodableValue(false));
          return;
        }
        result->NotImplemented();
      });
}

AsbVideoQuoteBridge::~AsbVideoQuoteBridge() { Shutdown(); }

void AsbVideoQuoteBridge::PostToUi(std::function<void()> fn) {
  {
    std::lock_guard<std::mutex> lock(ui_mutex_);
    ui_queue_.push(std::move(fn));
  }
  if (hwnd_) {
    ::PostMessageW(hwnd_, kAsbVideoQuoteDispatchMsg, 0, 0);
  }
}

void AsbVideoQuoteBridge::DrainUiCallbacks() {
  std::queue<std::function<void()>> local;
  {
    std::lock_guard<std::mutex> lock(ui_mutex_);
    std::swap(local, ui_queue_);
  }
  while (!local.empty()) {
    auto fn = std::move(local.front());
    local.pop();
    if (fn) fn();
  }
}

void AsbVideoQuoteBridge::Shutdown() {
  channel_ = nullptr;
  if (impl_) {
    impl_->Shutdown();
  }
}
