// [INPUT]: 依赖 Toybox.Application/Lang/WatchUi、VeloGlanceView 与 VeloGlanceSettingsMenu/Delegate
// [OUTPUT]: 导出 VeloGlanceApp 入口类，负责创建视图、提供机上 Menu2 设置页、响应配置变更与退出刷盘
// [POS]: Connect IQ DataField 应用入口，衔接系统生命周期、机上设置与 VeloGlanceView
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class VeloGlanceApp extends Application.AppBase {
    private var _view as VeloGlanceView? = null;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        _view = new VeloGlanceView();
        return [_view as Views];
    }

    function getSettingsView() as [Views] or [Views, InputDelegates] or Null {
        if (_view != null) { (_view as VeloGlanceView).setSettingsActive(true); }
        var menu = new VeloGlanceSettingsMenu();
        return [menu, new VeloGlanceSettingsDelegate(_view, menu)];
    }

    function onSettingsChanged() as Void {
        if (_view != null) {
            (_view as VeloGlanceView).reloadSettings();
        }
        WatchUi.requestUpdate();
    }

    function onStop(state as Dictionary?) as Void {
        if (_view != null) {
            (_view as VeloGlanceView).onAppStop();
        }
    }
}
