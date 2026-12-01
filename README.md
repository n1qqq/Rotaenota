# Rotaenota

使用 Godot 4.4 / GDScript 探索 Rotaeno 核心游玩逻辑的原型：通过转动设备改变音符相对玩家的角度，再结合触摸完成判定。

**当前处于框架阶段，尚不能完整游玩。** 已有主菜单、选曲、设置、谱面文本解析、传感器校准、三种输入模式的角度输出，以及音频播放、变速谱时间映射和暂停回滚；音符绘制、运动、判定和计分尚未实现。详见 [体感输入说明](docs/gyroscope-review.md) 和 [播放时间约定](docs/playback-clock.md)。

## 运行

1. 使用 Godot **4.4.1 Standard** 导入根目录的 `project.godot`，等待资源导入。
2. 按 F6 可查看单独的界面；完整入口使用 F5，从主菜单点击进入选曲。
3. 项目已启用鼠标模拟触摸，桌面可以操作菜单。选择 `demo_0` 对应歌曲并点击 START 后，按所选模式持握并静止两秒完成校准。八秒内未得到连续有效样本会显示失败并进入暂停，可点击 Resume 重试或 Back 返回；无手机传感器的普通桌面运行会进入失败状态。
4. 真实传感器输入需要导出至具备相应传感器的 Android / iOS 设备。Windows 上的普通运行不会提供手机的传感器读数；桌面调试需要注入模拟数据。[Godot Input 文档](https://docs.godotengine.org/en/4.4/classes/class_input.html)

项目使用 Mobile 渲染器，无 C# 或第三方插件依赖。`export_presets.cfg` 包含 Windows Desktop、Android 和 iOS 预设，导出路径尚为空，移动平台仍需安装对应导出模板并配置 SDK / 签名。打包时应将 `*.json, *.txt` 加入非资源文件导出过滤器，确保配置和谱面被包含；当前预设的 `include_filter` 为空。

不要直接运行 `level.tscn` 来测试正常启动：它依赖选曲界面写入的 `Globals.current_level_info`。

## 文件与流程

| 文件 | 当前职责 |
| --- | --- |
| `project.godot` | 主场景、Globals 自动加载、渲染器、鼠标模拟触摸及传感器开关 |
| `src/main_menu.gd` / `scn/main_menu.tscn` | 标题和点击进入选曲；脚本还保留了角度计算调试输出 |
| `src/level_select.gd` / `scn/level_select.tscn` | 扫描曲包、展示封面和信息、打开设置、启动关卡 |
| `src/level_list_item.gd` / `scn/level_list_item.tscn` | 曲包列表项和选择信号 |
| `src/settings.gd` / `scn/settings.tscn` | 输入模式、流速、时间偏移设置面板 |
| `src/globals.gd` | 共享设置、当前曲包及配置读取 |
| `src/chart_parser.gd` | 将自定义文本解析为 metadata / notes / lines 字典 |
| `src/level.gd` / `scn/level.tscn` | 校验曲包、加载背景和音频资源、整理谱面、启动传感器校准 |
| `src/level_playback.gd` | 共用播放时钟、音频延迟、静默开场、暂停与两秒回滚 |
| `src/bpm_map.gd` | 分段 BPM 的拍数与秒数双向映射 |
| `src/chart_timeline.gd` | 音符出现调度、稳定 ID、出现与判定记录 |
| `src/gyroscope_initializer.gd` | 连续静止采样、重力方向与三轴陀螺仪零偏估计、成功/失败信号 |
| `src/gyroscope_agent.gd` | 三种输入模式的角度、角速度、角加速度与有效状态 |
| `src/motion_math.gd` | 传感器读取、姿态范围、角度与 Catch 双侧角差 |
| `tests/motion_test.gd` | 无手机的合成输入、帧率和关卡生命周期验证 |
| `tests/preferences_test.gd` | 设置文件首次保存、读取容错回归测试 |
| `tests/settings_test.gd` | 设置翻页、大小调整按钮、范围和页面状态验证 |
| `tests/playback_test.gd` | BPM、offset、音频暂停回滚、音符去重和退出生命周期测试 |
| `demo/demo_0/` | 有音频和谱面的最小示例，目前只有一个音符 |
| `demo/demo_1/` | 不完整的配置示例；缺少歌曲和谱面，`config.json2` 不会被读取 |
| `res/` | 面板、背景、默认封面与七张音符贴图 |
| `icon.svg` | Godot 默认图标资源 |
| `*.uid` / `*.import` | 脚本 UID 和资源导入设置 |
| `.godot/` | Godot 自动生成缓存，已由 `.gitignore` 排除 |

主流程是 `main_menu → level_select → level`，设置面板挂在选曲界面下，打开时暂停场景树。关卡的 `Notes` 目前只是空的 Node；两层面板和背景由 TextureRect 显示。还没有实际的三维场景、音符节点或判定圈逻辑。

## 曲包

曲包目录结构：

```text
Levels/
└── my_song/
    ├── config.json
    ├── crt.txt
    ├── song.mp3
    └── jacket.png
```

游戏优先扫描 `user://Levels/` 的直接子目录。**只有该目录不存在时**才扫描 `res://demo/`；空的 Levels 目录也会阻止示例曲包出现。可以在 Godot 编辑器中打开用户数据文件夹来定位 `user://`。

```json
{
  "title": "My Song",
  "author": "Chart Author",
  "difficulty": "5",
  "jacket": "jacket.png",
  "chart": "crt.txt",
  "song": "song.mp3",
  "preview": ""
}
```

路径相对于曲包目录。封面缺失时使用内置占位图；歌曲和谱面缺失会导致关卡加载失败。支持播放 MP3、Ogg Vorbis 和 WAV 音频。`preview` 目前未使用；标题为空时从歌曲文件名推导。配置读取尚无完整的字段和类型校验，应保留上述字段。

## 谱面格式

语法是 `命令 | 子命令 : 参数 | 参数`。空行和空白可省略，支持 `//`、`#` 行注释和行尾注释。解析器先寻找 `//`，未找到才寻找 `#`，因此同一行不要混用两种注释标记。

```text
m | bpm : 105 | 0          // 从第 0 拍开始，BPM 为 105
n | s | b : 180 | 2        // 第 2 拍，180°，大 Slide
n | catch : 210 | 17.875   // 第 17.875 拍，210°，Catch
n | r | ccw : 2.5         // 第 2.5 拍，逆时针 Rotate
```

| 命令 | 参数与含义 |
| --- | --- |
| `m / meta` + `b / bpm` | `BPM值 | 起始拍` |
| `m / meta` + `l / line` | 线条元数据，行为未实现 |
| `n / note` + `t / tap` | `角度（度） | 拍数` |
| `n / note` + `s / slide / d / drag` | `角度 | 拍数`；小音符子类型 `s/small/l/little`，大音符 `b/big/L/Large` |
| `n / note` + `f / flick` | `角度 | 拍数` |
| `n / note` + `c / catch` | `角度 | 拍数` |
| `n / note` + `r / rotate` | `拍数`；顺时针子类型 `c/cw/clockwise/r/red`，逆时针 `cc/ccw/counterclockwise/b/blue` |

参数含义来自示例谱面约定，目前解析器仅拆分字段并将可解析的数值转为 int / float，不验证音符参数数量，也不将别名统一为同一种 type。Rotate 附加 `direction`，Slide 附加 `style`。`line` 元数据实际进入 `metadata`，返回的 `lines` 数组仍为空。

示例将 210° 标为左下方，对应数学角度约定：0° 向右，90° 向上。未来绘制到 Godot 二维画布时要处理屏幕 Y 轴向下的区别。`bpm_map.gd` 按 BPM 区段累加时间，支持乱序声明；同拍的 BPM 以最后声明为准，缺省为 120 BPM。第 0 拍对应谱面 0 秒，负时间按初始 BPM 外推。加载时验证 BPM 与音符拍数，并按出现时间排序。

## 播放与暂停

offset 定义为**音频延迟**，单位 ms。`+100` 表示音乐比谱面晚 100 ms；`-2000` 表示音乐比谱面早两秒。首次校准完成后开始计时，音乐首次响起前至少静默两秒：

| offset | 音乐开始 | 谱面到第 0 拍 |
| --- | --- | --- |
| -2000 ms | 第 2 秒 | 第 4 秒 |
| 0 ms | 第 2 秒 | 第 2 秒 |
| +100 ms | 第 2.1 秒 | 第 2 秒 |

Pause 冻结音频和谱面；应用失焦或转入后台同样进入暂停，返回前台后等待手动 Resume。Resume 自动重新校准，成功后再将音频和谱面回滚两秒；校准失败则返回暂停，再次 Resume 可重试。没有独立的 Recalibrate 按钮。回放这两秒期间禁用主动暂停。回滚至音频开头以前时播放静默。Back 停止并释放音频，返回选曲。

恢复时按音符判定时间筛选：早于暂停时间戳 200 ms 的音符不再出现；恰好在前 200 ms、以内及暂停之后的未判定音符正常出现，即使之前已提前显示。已有 perfect+、perfect、good、miss 等判定结果的音符均不再出现。当前提供调度信号与结果登记接口，尚无实际音符渲染器。详细状态与接口见 [播放时间约定](docs/playback-clock.md)。

## 空间与体感模型

目标是：音符在 timing `t` 到达角位置 `theta1`，玩家通过转动设备改变它在屏幕上的相对角位置；`phi` 不作为命中条件。径向距离由接近 timing 的过程决定，视觉上可以用二维极坐标表现，不必为每个音符创建三维物体。

Catch 在设备正左和正右各有判定点，因此设备旋转 180° 后可由另一侧接住同一角位置的音符。Rotate 按旋转角加速度判定，与起始设备角度无关。两者均不需要保存设备累计转过的圈数；角度 wrap 本身不是缺陷。

角度统一使用弧度，逆时针为正。HANDHOLD 和 ACCEL 以屏幕上方朝上时的屏幕右侧为固定 0°，不随校准持握角改变；DESKTOP 以校准完成时的屏幕右侧为 0°。忽略 phi 的判定，并不意味着可以忽略设备倾斜对传感器坐标的影响。当前代码提供了体感输出，尚未接到音符绘制或完整判定上，公式及有效范围见 [角度模型](docs/gyroscope-review.md#角度模型)。

## 设置与当前缺口

三种模式的目标定义如下，默认使用 HANDHOLD：

| 模式 | 输入与角度含义 | 使用边界 |
| --- | --- | --- |
| HANDHOLD | 陀螺仪方向盘模式，表示手持设备的屏幕内倾斜角 | 不处理设备水平放置时的角度 |
| DESKTOP | 平放设备在桌面上的陀螺仪模式，以进入关卡并完成校准时的朝向为零点 | 不处理设备竖直放置（例如挂壁电视机）时的角度 |
| ACCEL | 加速度计模式，不关心设备在世界中的方位，只关心绕屏幕法线的偏转 | 依赖重力在屏幕平面的投影；水平放置时仅靠加速度计无法测出这种旋转 |

DESKTOP 指设备平放的使用方式。三种模式现已分别计算角度；HANDHOLD / DESKTOP 积分三轴陀螺仪，ACCEL 从平滑后的加速度重力投影估计角度。调用方须检查 `angle_valid` 和 `acceleration_valid`。暂停、失焦、输入中断或进入不支持姿态后需要重新校准；DESKTOP 的零点随新校准更新。

默认流速为 4，界面范围 1–8；默认音频延迟为 0 ms，范围 ±2000 ms。`render_timing = 4` 表示音符提前四拍进入调度，跨 BPM 变化时按拍数计算出现时间。流速与 `render_pool = 128` 尚未接入音符运动和对象池。

设置底部使用 Previous / Next 切换两页：第一页为输入模式、速度和延迟；第二页顶部左半区域显示 Pause on sensor failure 开关，不显示解释文本，原速度区显示 Note size，原延迟区显示 Note Distance。音符大小默认 1，音符距离默认 5，均为 1–10，使用 ±1、±0.1、±0.01 按钮调整，分别保存为 `note_size` 和 `note_distance`；实际音符渲染尚未实现，这两个设置暂不影响画面。翻页保留修改，点击 SET! 保存两页的设置。

**Pause on sensor failure** (default: Off): Automatically pause on sampling failure, abnormal readings, or an unsupported device pose. When off, playback continues; pause and resume to recalibrate. This preference does not disable pausing when the app loses focus or enters the background.

设置使用 `user://preferences.json`，首次保存会自动创建文件。配置缺失时使用默认值；JSON 损坏或顶层不是对象时保留当前设置并输出警告。字段逐项验证，缺失、类型错误或超出范围的值不会覆盖当前值（启动时为默认值），其他有效字段仍会加载。读写失败会输出警告；保存逻辑集中在 `Globals.save_config()`。

## 模拟验证

在项目目录运行（`godot` 可替换为 Godot 4.4.1 可执行文件路径）：

```text
godot --headless --path . --script tests/motion_test.gd
godot --headless --path . --script tests/preferences_test.gd
godot --headless --path . --script tests/settings_test.gd
godot --headless --path . --script tests/playback_test.gd
```

体感测试通过 `feed_sample(gyro, gravity, delta)` 输入已知三维姿态对应的数据，验证三种模式、校准零偏、跨 ±π、30/60/120 FPS、Catch 半圈等价、Rotate 加减速和实际关卡节点生命周期。测试不会修改用户偏好文件。通过模拟测试不代表已经验证手机噪声、漂移和延迟。

## 后续开发

继续开发的主要顺序：

1. 在手机上验证体感方向、漂移和滤波延迟，调节校准及判定阈值。
2. 实现音符池、接近动画、触摸角度转换及各类音符判定。
3. 补齐计分、结果、曲包配置校验和移动设备音画同步实测。

当前列表项会在触摸按下和松开时各触发一次选择；音符贴图虽已存在，还未被游戏脚本使用。
