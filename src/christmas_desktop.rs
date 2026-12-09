use eframe::egui::{self, pos2, Color32, Painter, Rect, Shape, Stroke};
use std::{
    fs, io,
    os::windows::process::CommandExt,
    process::{Child, Command, Stdio},
    time::{Duration, Instant},
};

const RENDERER: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/daozai-christmas-desktop.exe"));

#[derive(Default)]
pub struct DesktopSnow {
    child: Option<Child>,
    wanted: bool,
    notified: bool,
    next_check: Option<Instant>,
}

impl DesktopSnow {
    pub fn sync(&mut self, wanted: bool, ctx: &egui::Context) -> Option<&'static str> {
        let now = Instant::now();
        if wanted != self.wanted {
            self.wanted = wanted;
            self.notified = false;
            self.next_check = None;
            if !wanted {
                if let Some(child) = &mut self.child {
                    // 关闭管道后由渲染器在 UI 线程撤下窗口并退出。
                    child.stdin.take();
                }
            }
        }
        if self.next_check.is_some_and(|deadline| now < deadline) {
            return None;
        }
        if let Some(child) = &mut self.child {
            if let Ok(Some(exit)) = child.try_wait() {
                let exited_on_its_own = child.stdin.is_some();
                self.child = None;
                if wanted && exited_on_its_own {
                    self.check_after(ctx, Duration::from_secs(5));
                    return self.report(if exit.code() == Some(2) {
                        crate::tr!(
                            "独立版圣诞桌面正在运行，退出后岛仔会接管落雪",
                            "Quit the standalone Christmas Desktop to let Daozai take over."
                        )
                    } else {
                        crate::tr!(
                            "桌面落雪已退出，稍后会重新启动",
                            "Desktop snow stopped and will retry shortly."
                        )
                    });
                }
            } else {
                self.check_after(ctx, Duration::from_millis(if wanted { 2000 } else { 250 }));
                return None;
            }
        }
        if !wanted {
            self.next_check = None;
            return None;
        }
        match launch() {
            Ok(child) => {
                self.child = Some(child);
                self.check_after(ctx, Duration::from_secs(2));
                None
            }
            Err(_) => {
                self.check_after(ctx, Duration::from_secs(5));
                self.report(crate::tr!(
                    "暂时无法启动桌面落雪，稍后会重试",
                    "Could not start desktop snow. Retrying shortly."
                ))
            }
        }
    }

    fn check_after(&mut self, ctx: &egui::Context, delay: Duration) {
        self.next_check = Some(Instant::now() + delay);
        ctx.request_repaint_after(delay);
    }

    fn report(&mut self, text: &'static str) -> Option<&'static str> {
        let first = !self.notified;
        self.notified = true;
        first.then_some(text)
    }
}

fn launch() -> io::Result<Child> {
    let directory = crate::model::config_dir().join("christmas-desktop");
    fs::create_dir_all(&directory)?;
    let executable = directory.join("daozai-christmas-desktop-1.2.1.exe");
    if !fs::read(&executable).is_ok_and(|bytes| bytes == RENDERER) {
        crate::model::atomic_write(&executable, RENDERER)?;
    }
    Command::new(&executable)
        .arg("--daozai")
        .arg(directory)
        .arg(std::process::id().to_string())
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .creation_flags(0x08000000)
        .spawn()
}

pub(crate) fn paint_island(painter: &Painter, panel: Rect, radius: f32) {
    // 雪沿留在岛体上缘内侧，把按钮和文字区域留给原有内容。
    let margin = radius.min(panel.width() * 0.25) + 2.0;
    let span = (panel.width() - margin * 2.0).min(108.0);
    if span < 12.0 || panel.height() < 12.0 {
        return;
    }
    let width = (span * 0.34).clamp(10.0, 27.0);
    let y = panel.top() + 2.5;
    let stroke = Stroke::new(2.6, Color32::from_rgb(232, 244, 255));
    for (x, length) in [
        (panel.left() + margin, width),
        (panel.right() - margin - width * 0.7, width * 0.7),
    ] {
        painter.add(Shape::line(
            vec![
                pos2(x, y + 0.6),
                pos2(x + length * 0.32, y),
                pos2(x + length * 0.66, y + 0.9),
                pos2(x + length, y + 0.3),
            ],
            stroke,
        ));
        painter.circle_filled(pos2(x + length * 0.32, y + 1.45), 1.6, stroke.color);
    }
}
