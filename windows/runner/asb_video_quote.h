#ifndef RUNNER_ASB_VIDEO_QUOTE_H_
#define RUNNER_ASB_VIDEO_QUOTE_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <functional>
#include <memory>
#include <mutex>
#include <queue>
#include <string>

inline constexpr UINT kAsbVideoQuoteDispatchMsg = WM_APP + 43;

// Zero-FFmpeg Windows Media Foundation bridge for `ir.asbpub.app/video_quote`:
// - Ambient audio preview via IMFPMediaPlayer
// - H.264/AAC MP4 export via IMFSinkWriter + IMFSourceReader (with fade-in/out)
class AsbVideoQuoteBridge {
 public:
  AsbVideoQuoteBridge(HWND hwnd, flutter::BinaryMessenger* messenger);
  ~AsbVideoQuoteBridge();

  void DrainUiCallbacks();
  void Shutdown();

 private:
  struct Impl;
  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<Impl> impl_;
  std::mutex ui_mutex_;
  std::queue<std::function<void()>> ui_queue_;

  void PostToUi(std::function<void()> fn);
};

#endif  // RUNNER_ASB_VIDEO_QUOTE_H_
