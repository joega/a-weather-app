#pragma once
#include <hyprland/src/desktop/DesktopTypes.hpp>
#include <string>

namespace Render {
class CRenderContext;
}

namespace AWeatherApp {
void rainPrecheck(PHLMONITOR monitor);
void rainPrepareFrame(PHLMONITOR monitor);
void rainStage(Render::CRenderContext& context);
std::string rainRequest(std::string input);
void rainShutdown();
} // namespace AWeatherApp
