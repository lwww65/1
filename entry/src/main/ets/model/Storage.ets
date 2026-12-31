import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { LabState, LoadOutcome, RunReport, SaveResult } from './Types';
import { createDefaultState } from './Defaults';
import { decodeReport, decodeState, encodeBaseSnapshot, encodeReport, utf8ByteLength } from './Codec';

export const STORE_NAME: string = 'suguang_link_lab';
export const BASE_KEY: string = 'lab_base_v1';
export const LOG_INDEX_KEY: string = 'lab_log_index_v1';
export const LOG_KEY_PREFIX: string = 'lab_run_';
/**
 * 保守自检阈值（字节）：API 17 本机 SDK 的 MAX_VALUE_LENGTH 注释为 8192 字符；
 * 官网文档对上限的口径随后续版本变化，这里以 8000 UTF-8 字节做与版本无关的保守校验。
 */
export const PREF_VALUE_GUARD: number = 8000;

function splitIds(raw: string): string[] {
  const ids: string[] = [];
  if (raw.length === 0) {
    return ids;
  }
  const parts: string[] = raw.split(',');
  for (let i = 0; i < parts.length; i++) {
    if (parts[i].length > 0) {
      ids.push(parts[i]);
    }
  }
  return ids;
}

function containsId(ids: string[], id: string): boolean {
  for (let i = 0; i < ids.length; i++) {
    if (ids[i] === id) {
      return true;
    }
  }
  return false;
}

/**
 * Preferences 仓储。
 * 基础状态保存在一个键，每条执行记录独立保存；写入后 flush()，
 * 读取时检查版本与结构，损坏或版本不符则回退默认状态而不是崩溃。
 */
export class LabStorage {
  private store?: preferences.Preferences;

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.store === undefined) {
      this.store = await preferences.getPreferences(context, { name: STORE_NAME });
    }
  }

  isReady(): boolean {
    return this.store !== undefined;
  }

  async load(includeLogs: boolean = true): Promise<LoadOutcome> {
    const fallback: LabState = createDefaultState();
    const store: preferences.Preferences | undefined = this.store;
    if (store === undefined) {
      return { state: fallback, restored: false, notice: '本机存储尚未初始化，已使用默认配置' };
    }
    try {
      const exists: boolean = await store.has(BASE_KEY);
      if (!exists) {
        return { state: fallback, restored: false, notice: '首次启动：已载入默认规则与设备' };
      }
      const rawBase: string = await store.get(BASE_KEY, '') as string;
      const base: LabState | null = decodeState(rawBase);
      if (base === null) {
        return { state: fallback, restored: false, notice: '本机存档损坏或版本不兼容，已回退默认配置' };
      }
      if (!includeLogs) {
        base.logs = [];
        return { state: base, restored: true, notice: '已恢复本机基础配置' };
      }
      const rawIndex: string = await store.get(LOG_INDEX_KEY, '') as string;
      const ids: string[] = splitIds(rawIndex);
      const logs: RunReport[] = [];
      let skipped: number = 0;
      for (let i = 0; i < ids.length; i++) {
        const rawLog: string = await store.get(LOG_KEY_PREFIX + ids[i], '') as string;
        const report: RunReport | null = decodeReport(rawLog);
        if (report === null) {
          skipped++;
        } else {
          logs.push(report);
        }
      }
      base.logs = logs;
      const notice: string = '已从上一次本机状态恢复：' + base.rules.length.toString() + ' 条规则 · ' +
        logs.length.toString() + ' 条记录' + (skipped > 0 ? '（跳过 ' + skipped.toString() + ' 条损坏记录）' : '');
      return { state: base, restored: true, notice: notice };
    } catch (error) {
      return { state: fallback, restored: false, notice: '读取本机存档失败，已使用默认配置' };
    }
  }

  async save(state: LabState, includeLogs: boolean = true): Promise<SaveResult> {
    const store: preferences.Preferences | undefined = this.store;
    if (store === undefined) {
      return { ok: false, message: '本机存储尚未初始化，保存失败' };
    }
    try {
      const baseRaw: string = encodeBaseSnapshot(state);
      if (utf8ByteLength(baseRaw) > PREF_VALUE_GUARD) {
        return { ok: false, message: '规则与设备快照超出单值容量，未保存' };
      }
      if (!includeLogs) {
        await store.put(BASE_KEY, baseRaw);
        await store.flush();
        return { ok: true, message: '已保存到本机' };
      }
      const oldIds: string[] = splitIds(await store.get(LOG_INDEX_KEY, '') as string);
      const newIds: string[] = [];
      for (let i = 0; i < state.logs.length; i++) {
        newIds.push(state.logs[i].id);
      }
      await store.put(BASE_KEY, baseRaw);
      await store.put(LOG_INDEX_KEY, newIds.join(','));
      for (let i = 0; i < state.logs.length; i++) {
        const reportRaw: string = encodeReport(state.logs[i]);
        if (utf8ByteLength(reportRaw) > PREF_VALUE_GUARD) {
          return { ok: false, message: '第 ' + (i + 1).toString() + ' 条执行记录超出单值容量，未保存' };
        }
        await store.put(LOG_KEY_PREFIX + state.logs[i].id, reportRaw);
      }
      for (let i = 0; i < oldIds.length; i++) {
        if (!containsId(newIds, oldIds[i])) {
          await store.delete(LOG_KEY_PREFIX + oldIds[i]);
        }
      }
      await store.flush();
      return { ok: true, message: '已保存到本机' };
    } catch (error) {
      return { ok: false, message: '保存失败，当前改动仅保留在内存中' };
    }
  }
}
