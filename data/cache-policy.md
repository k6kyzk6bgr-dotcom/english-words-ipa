# 英语 IPA 词库缓存窗口策略

数据：`lessons.json`（30 课，每课 10 词 + 10 句）+ `audio/lesson-<id>/<word>.mp3`。
实测体积（2026-12-22，第 10–20 课 110 个单词音频）：单课音频约 45–59 KB（均值约 52 KB），
单课词库 JSON 约 2.9 KB。窗口内最多 16 课，合计约 0.9 MB，手机上可忽略；错词音频每个约 5 KB。

## 规则

1. **窗口定义**：设 `current` = 正在学 / 下一课的 id（老大当前第 10 课）。
   保留窗口 = `[current-5 .. current+10] ∩ [1..total]`，即最近 5 课已学 + 当前课 + 未来 10 课，
   最多 16 课。例：`current=10, total=30` → 保留第 5–20 课（本次预生成的 10–20 课音频正好覆盖当前+未来）。
   开头 `current=1` → 1–11 课；结尾 `current=30` → 25–30 课；全部学完 `current=31` → 只留最近 5 课 26–30。
2. **预下载**：App 启动时、以及每次学完推进后，按窗口补齐缺失课（先下当前课，再按 id 升序下未来课）。
   下载写临时文件、校验完整（大小/hash）后再原子改名入缓存；失败的课下次启动/联网时重试，不阻塞学习。
3. **学完推进触发**：只有学完的正是 `current` 时才 `current += 1`，随即重算窗口：
   下载新进入窗口远端的一课（如学完第 10 课 → 下载第 21 课），清理滑出窗口的最旧一课（第 5 课）。
   重学旧课、预习未来课不推进、不滑动窗口；临时回看窗口外旧课只单独拉取该课，不清理未来课缓存。
4. **错词本永久**：错词条目（词/IPA/释义/例句）独立存错词本，不随整课清理丢失；
   错词音频文件在整课清理时豁免删除。错词被移出/掌握后，若其所属课已在窗口外，下一次清理时再删该文件。
5. **清理安全**：先下载后清理；任一下载失败（离线/弱网）本轮跳过清理，避免新课没下好先把旧课删了。
   正在播放/正在下载的课不清理。`lessons.json` 本体只有约 85 KB，可整包常驻，只对音频做窗口清理；
   若以后课数大增，再按同一窗口拆分词库文件。

## 参考实现（JS，纯逻辑可单测）

```js
// ---- english-ipa cache window: pure logic, no I/O, unit-testable ----
export const FUTURE_LESSONS = 10; // 预下载未来 10 课
export const PAST_LESSONS = 5;    // 保留最近 5 课（已学）

/** current = 正在学/下一课的 id；学完全部时 current = total + 1。
 *  返回应保留的课 id 数组：[current-5 .. current+10] ∩ [1..total]。
 *  例：current=10,total=30 -> 5..20（5 旧 + 当前 + 10 未来 = 16 课）；
 *      current=1 -> 1..11；current=30 -> 25..30；current=31（学完）-> 26..30。 */
export function keepWindow(current, total) {
  if (!Number.isInteger(total) || total <= 0) return [];
  const cur = Math.min(Math.max(1, Math.trunc(current) || 1), total + 1);
  const lo = Math.max(1, cur - PAST_LESSONS);
  const hi = Math.min(total, cur + FUTURE_LESSONS);
  const out = [];
  for (let id = lo; id <= hi; id++) out.push(id);
  return out;
}

/** 给定当前进度与已缓存课 id，算出要下载 / 要清理的课。 */
export function planCache({ current, total, cached }) {
  const keep = keepWindow(current, total);
  const keepSet = new Set(keep);
  const cachedSet = new Set(cached);
  return {
    keep,
    download: keep.filter((id) => !cachedSet.has(id)),
    evict: [...cachedSet].filter((id) => !keepSet.has(id)).sort((a, b) => a - b),
  };
}

/** 学完一课才推进：只有学完的正是 current 时 current 才 +1；
 *  重学旧课 / 预习未来课不推进、不触发窗口滑动。 */
export function onLessonCompleted({ current, total, cached }, completedId) {
  const nextCurrent = completedId === current ? current + 1 : current;
  return { current: nextCurrent, plan: planCache({ current: nextCurrent, total, cached }) };
}

export const fileKey = (lessonId, slug) => `lesson-${lessonId}/${slug}.mp3`;

/** 错词本永久保留：清理整课时，错词音频文件豁免删除。
 *  filesByLesson: Map<lessonId, slug[]>；wrongKeys: Set<fileKey>。
 *  返回真正要删的文件与因错词保留的文件（错词移出后，下次清理再删）。 */
export function planFileEviction({ evictLessons, filesByLesson, wrongKeys }) {
  const deleteFiles = [], retainFiles = [];
  for (const id of evictLessons) {
    for (const slug of filesByLesson.get(id) ?? []) {
      const key = fileKey(id, slug);
      (wrongKeys.has(key) ? retainFiles : deleteFiles).push(key);
    }
  }
  return { deleteFiles, retainFiles };
}

/** 执行计划：先下载、后清理；任一下载失败则本轮不清理（离线/弱网不丢旧缓存）。
 *  io 由 App 注入：downloadLesson(id)、deleteLesson(id, {retainFiles})，便于单测用假实现。 */
export async function syncCache(io, plan, filePlan = { deleteFiles: [], retainFiles: [] }) {
  const downloaded = [], failed = [];
  for (const id of plan.download) {
    try { await io.downloadLesson(id); downloaded.push(id); }
    catch (e) { failed.push({ id, error: String(e?.message ?? e) }); }
  }
  if (failed.length > 0) return { downloaded, failed, evicted: [], skippedEviction: true };
  const evicted = [];
  for (const id of plan.evict) {
    await io.deleteLesson(id, { retainFiles: filePlan.retainFiles });
    evicted.push(id);
  }
  return { downloaded, failed, evicted, skippedEviction: false };
}
```

## 测试（Node，已实测通过：16 条断言）

```js
import assert from "node:assert";
import { keepWindow, planCache, onLessonCompleted, planFileEviction, fileKey, syncCache } from "./cache-policy.mjs";
const range=(a,b)=>Array.from({length:b-a+1},(_,i)=>a+i);
assert.deepEqual(keepWindow(10,30), range(5,20));   // 老大当前第10课：保留5-20
assert.deepEqual(keepWindow(1,30), range(1,11));    // 开头不越界
assert.deepEqual(keepWindow(30,30), range(25,30));  // 结尾不越界
assert.deepEqual(keepWindow(31,30), range(26,30));  // 学完全部：只留最近5课
assert.deepEqual(planCache({current:10,total:30,cached:range(5,20)}),
  {keep:range(5,20),download:[],evict:[]});
const adv = onLessonCompleted({current:10,total:30,cached:range(5,20)}, 10);
assert.equal(adv.current, 11);
assert.deepEqual(adv.plan.download, [21]);          // 推进触发预下载新一课
assert.deepEqual(adv.plan.evict, [5]);              // 同时清理滑出窗口的最旧课
const redo = onLessonCompleted({current:10,total:30,cached:range(5,20)}, 7);
assert.equal(redo.current, 10);                     // 重学旧课不推进
assert.deepEqual(redo.plan.download, []); assert.deepEqual(redo.plan.evict, []);
const fp = planFileEviction({evictLessons:[5],
  filesByLesson:new Map([[5,["nice","meet"]]]),
  wrongKeys:new Set([fileKey(5,"meet")])});
assert.deepEqual(fp.deleteFiles, ["lesson-5/nice.mp3"]);
assert.deepEqual(fp.retainFiles, ["lesson-5/meet.mp3"]); // 错词永久保留
let deleted=[];
const ok = await syncCache({downloadLesson:async()=>{},deleteLesson:async(id)=>deleted.push(id)},
  {download:[21],evict:[5]});
assert.deepEqual(ok.evicted,[5]); assert.deepEqual(deleted,[5]);
deleted=[];
const bad = await syncCache({downloadLesson:async()=>{throw new Error("offline")},
  deleteLesson:async(id)=>deleted.push(id)}, {download:[21],evict:[5]});
assert.equal(bad.skippedEviction,true); assert.deepEqual(deleted,[]); // 下载失败不清理
console.log("ALL TESTS PASS (16 assertions)");
```
