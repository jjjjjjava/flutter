#include "pen_probe.h"

#include <commctrl.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <chrono>
#include <cmath>
#include <future>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

namespace {
using namespace std::chrono_literals;
using Value = flutter::EncodableValue;

// Only the injector runs off the window thread.
std::future<std::string> injection;
bool stress = false;
int updates = 0;
int downs = 0;
int ups = 0;
int failed_reads = 0;
std::ostringstream samples;

std::string InjectCurve(HWND view) {
  RECT rect = {};
  GetClientRect(view, &rect);
  if (rect.right < 300 || rect.bottom < 220) {
    return "Window too small";
  }
  auto device = CreateSyntheticPointerDevice(PT_PEN, 1, POINTER_FEEDBACK_NONE);
  if (!device) {
    return "CreateSyntheticPointerDevice failed " +
           std::to_string(GetLastError());
  }
  POINTER_TYPE_INFO input = {};
  input.type = PT_PEN;
  auto& pen = input.penInfo;
  auto& info = pen.pointerInfo;
  info.pointerType = PT_PEN;
  info.pointerId = 1;
  pen.penMask = PEN_MASK_PRESSURE;
  std::string failure;
  // Keep the arc inside this test view. Do not target any other window.
  for (int i = 0; i <= 121; ++i) {
    const int step = i == 121 ? 120 : i;
    POINT p = {rect.right / 2 - 120 + 2 * step,
               rect.bottom / 2 + static_cast<LONG>(std::lround(
                                     76 * std::sin(step * 0.10471975512)))};
    if (!ClientToScreen(view, &p) ||
        GetForegroundWindow() != GetAncestor(view, GA_ROOT) ||
        WindowFromPoint(p) != view) {
      failure = GetForegroundWindow() != GetAncestor(view, GA_ROOT)
                    ? "Test window is not in the foreground"
                    : "Test view is covered or outside the desktop";
      break;
    }
    info.ptPixelLocation = p;
    info.pointerFlags = POINTER_FLAG_INRANGE;
    if (i == 121) {
      info.pointerFlags |= POINTER_FLAG_UP;
      pen.pressure = 0;
    } else {
      info.pointerFlags |= POINTER_FLAG_INCONTACT |
                           (i == 0 ? POINTER_FLAG_DOWN : POINTER_FLAG_UPDATE);
      pen.pressure = static_cast<UINT32>(256 + 4 * step);
    }
    if (!InjectSyntheticPointerInput(device, &input, 1)) {
      failure = "Injection failed at " + std::to_string(i) + " code " +
                std::to_string(GetLastError());
      break;
    }
    std::this_thread::sleep_for(4ms);
  }
  // Allow the final pointer message to reach both the window and Dart.
  std::this_thread::sleep_for(250ms);
  DestroySyntheticPointerDevice(device);
  return failure;
}

LRESULT CALLBACK
Observe(HWND view, UINT message, WPARAM wp, LPARAM lp, UINT_PTR, DWORD_PTR) {
  bool pause = false;
  if (injection.valid() &&
      (message == WM_POINTERUPDATE || message == WM_POINTERDOWN ||
       message == WM_POINTERUP)) {
    const UINT32 id = GET_POINTERID_WPARAM(wp);
    POINTER_INFO info = {};
    if (!GetPointerInfo(id, &info)) {
      ++failed_reads;
    } else if (info.pointerType == PT_PEN) {
      if (message == WM_POINTERDOWN) {
        ++downs;
      } else if (message == WM_POINTERUP) {
        ++ups;
      } else if (info.pointerFlags & POINTER_FLAG_INCONTACT) {
        ++updates;
        UINT32 count = info.historyCount;
        std::vector<POINTER_PEN_INFO> history(count);
        if (!count || !GetPointerPenInfoHistory(id, &count, history.data()) ||
            count != history.size()) {
          ++failed_reads;
        } else {
          for (UINT32 n = count; n > 0; --n) {
            const auto& pen = history[n - 1];
            const auto& point = pen.pointerInfo;
            if (!(point.pointerFlags & POINTER_FLAG_INCONTACT)) {
              continue;
            }
            POINT pos = point.ptPixelLocation;
            if (!ScreenToClient(view, &pos)) {
              ++failed_reads;
              continue;
            }
            samples << updates << ',' << count << ',' << n - 1 << ',' << pos.x
                    << ',' << pos.y << ',' << pen.pressure << ','
                    << point.PerformanceCount << '\n';
          }
        }
        pause = stress && updates % 3 == 1;
      }
    }
  }
  const auto result = DefSubclassProc(view, message, wp, lp);
  // Only the second run deliberately slows this window's message pump.
  if (pause) {
    Sleep(45);
  }
  return result;
}
}  // namespace

void InstallPenProbe(HWND view, flutter::BinaryMessenger* messenger) {
  const bool hooked = SetWindowSubclass(view, Observe, 1, 0) != FALSE;
  flutter::MethodChannel<Value> channel(
      messenger, "pen_probe", &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([view, hooked](const auto& call, auto result) {
    if (!hooked) {
      result->Error("hook", "Cannot observe Flutter view");
      return;
    }
    if (call.method_name() == "start") {
      SetForegroundWindow(GetAncestor(view, GA_ROOT));
      stress = std::get<bool>(*call.arguments());
      updates = downs = ups = failed_reads = 0;
      samples.str("");
      injection = std::async(std::launch::async, InjectCurve, view);
      result->Success();
    } else if (call.method_name() == "poll") {
      if (injection.wait_for(0ms) != std::future_status::ready) {
        result->Success();
        return;
      }
      auto failure = injection.get();
      if (!failure.empty()) {
        result->Error("input", failure);
        return;
      }
      if (downs != 1 || ups != 1 || failed_reads || !updates) {
        result->Error("capture",
                      "Incomplete Win32 stroke. Down, move, up, errors = " +
                          std::to_string(downs) + ", " +
                          std::to_string(updates) + ", " + std::to_string(ups) +
                          ", " + std::to_string(failed_reads));
        return;
      }
      result->Success(Value(samples.str()));
    } else {
      result->NotImplemented();
    }
  });
}
