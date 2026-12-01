# 播放时间约定

## 三个时间坐标

- `chart_seconds`：谱面时间，第 0 拍为 0 秒；预备阶段可以为负。
- `chart_beat`：用分段 BPM 将谱面秒数映射为拍数。
- 音频源时间：`chart_seconds - offset / 1000.0`，负数表示虚拟静默，不向音频播放器传入负 seek。

offset 为音频延迟：正数使音乐晚于谱面，负数使音乐早于谱面。进入关卡时固定本次 offset。首次校准完成后开始计时，定义：

```text
initial_lead = 2 + max(0, -offset_seconds)
chart_seconds = elapsed_seconds - initial_lead
音乐开始时刻 = initial_lead + offset_seconds
谱面第 0 拍时刻 = initial_lead
```

所以 -2000 ms 对应音乐第 2 秒开始、谱面第 4 秒到第 0 拍；+100 ms 对应音乐第 2.1 秒开始、谱面第 2 秒到第 0 拍。静默由时间轴提供，无需修改音频文件。校准等待时间不计入上述两秒。

## 时钟与音频同步

`level_playback.gd` 使用 `Time.get_ticks_usec()` 的单调时间推进谱面，不累计渲染帧 delta。开始和恢复音频时，用 `AudioServer.get_time_to_next_mix()` 与缓存的 `get_output_latency()` 估算输出延迟，选择对应源位置；错过开始边界的帧直接从当前时间对应位置播放。暂停期间时钟不前进，恢复后重置墙钟采样点。

这是面向单首短曲的系统时钟方案，参照 [Godot 4.4 音频同步说明](https://docs.godotengine.org/en/4.4/tutorials/audio/sync_with_audio.html)。它不持续用音频硬件时钟纠偏；实际输出延迟取决于驱动估算，长时间漂移、蓝牙和移动设备音画同步仍需实测。测试的 `manual_clock` 用于确定性推进，关闭输出延迟补偿后检查逻辑边界，不代表物理扬声器的测量。

播放器作为关卡子节点创建，采用 `PROCESS_MODE_ALWAYS` 并显式控制暂停，保证菜单仍可恢复/退出。退出立即停止；场景释放时播放器一起释放。歌曲结束且最后音符完成后停止时钟与传感器，显示分数等级和成就。

## BPM 映射

`bpm_map.gd` 对 BPM 变化点按拍排序，逐段累计 `拍差 × 60 / BPM`。变化点当拍即使用新 BPM；同拍多次声明取最后一次。第 0 拍默认 120 BPM，可由谱面覆盖。负拍与负秒按第 0 拍的 BPM 外推。

BPM 必须为有限正数，变化拍必须为有限非负数，非法数据拒绝启动。`beat_to_seconds()` 与 `seconds_to_beat()` 提供双向映射。音符提前拍数为 `note_distance × 4 / note_speed`，出现时刻由 `beat_to_seconds(note_beat - lead_beats)` 计算，并至少提前 160 ms 显示；跨变速区间按拍数积分。

## 暂停与回滚

1. 正常播放时 Pause 同时冻结时钟、音频和场景树，并移除体感节点。
2. Resume 解除场景树暂停，自动启动体感重新校准，此时音乐与谱面仍冻结。没有独立的 Recalibrate 按钮。校准失败返回暂停，再次 Resume 可重试。
3. 校准成功后谱面时间减去两秒，音乐从对应源时间重新播放。若源时间为负，先回放静默。
4. 回放达到暂停前的时间以前，暂停按钮禁用。
5. 失焦或应用转入后台会进入暂停界面；返回前台不会自动恢复，需手动 Resume。传感器失效只有在开启 `Pause on sensor failure` 时自动暂停，默认关闭。关闭时播放继续，但无效体感输入需要手动暂停后重新校准。这些强制暂停可中断回放锁定期，恢复只继续剩余回放，不叠加新的两秒回滚，也不解除原锁定。
6. Back 无论是否暂停都停止音频、解除场景树暂停并返回选曲。

## 音符调度接口

`chart_timeline.gd` 以谱面源数组下标作为稳定 ID，同拍和弦不会合并。`take_visible()` 在每轮播放中到达出现时刻后只返回一次，并记入 `shown_ids`；回滚时重新建立本轮出现记录。

`take_prepared()` 使用独立游标，按可用池容量返回到达预备时刻的音符。预备时刻为 `beat_to_seconds(seconds_to_beat(spawn_seconds) - render_timing)`，默认在出现前四拍准备隐藏实例，不写入 `shown_ids`。预备每帧最多 8 个音符，对象池默认保留 128 个实例；同时可见数量超限时按需扩容，释放后收回超额实例。

`level.gd` 发出 `note_spawned(note)`，其中包含原始字段及 `id`、`beat`、`time_seconds`、`spawn_seconds`、`prepare_seconds`。绘制对象池将活动音符对应实例取消隐藏，按当前时间显示；判定引擎用 `judged` 信号登记确认结果（`perfect+` / `perfect` / `good` / `miss`），用 `released` 信号移除活动音符并将实例交回池中。两者分开，以保留提前确认、等待 timing 释放的音符。

回滚时清空活动音符及 `Notes` 容器，将绘制实例隐藏交回池中，发出 `notes_cleared_for_rewind`，重置预备和显示游标、清除本轮出现记录并保留所有判定结果。筛选下限为暂停前的谱面时间减 0.2 秒：判定时间早于下限的音符不再发出，恰好在下限或之后的未判定音符可以重新出现。已有任何判定结果（包括 perfect+、perfect、good、miss）的音符始终排除。筛选不使用音符提前出现的时刻，也不使用回滚后的时间。

允许重现的音符若已在回滚起点之前开始接近，会在恢复的首个时钟更新中立即重新发出；其他音符等到出现时刻再发出。后续暂停只会推进筛选下限，不会复活更早已排除的音符。判定引擎同步重置队列和输入历史，但保留确认结果与得分；超时自动 Miss。

## 验证

运行 `godot --headless --path . --script tests/playback_test.gd`，覆盖正负 offset、两秒静默、BPM 边界与逆映射、暂停冻结、两秒回滚锁定、强制中断、负源时间静默、音符记录保留，以及实际关卡校准/暂停/退出的节点生命周期。
