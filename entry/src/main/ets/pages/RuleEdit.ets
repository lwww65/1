import common from '@ohos.app.ability.common';
import router from '@ohos.router';
import {
  CompareOp,
  Condition,
  DeviceAction,
  DeviceKind,
  LabState,
  MatchMode,
  MetricKey,
  MetricMeta,
  DeviceMeta,
  Rule
} from '../model/Types';
import {
  DEVICE_METAS,
  MAX_RULE_NAME_LENGTH,
  METRICS,
  OP_OPTIONS,
  compareSymbol,
  describeCondition,
  deviceMeta,
  deviceStateText,
  formatNumber,
  metricMeta
} from '../model/Metadata';
import { createDefaultState } from '../model/Defaults';
import { cloneState, findRule } from '../model/Clone';
import { LabStorage } from '../model/Storage';
import { hasDuplicateRuleName, nextRuleId, validateRule } from '../model/Validation';
import {
  C_AMBER,
  C_BG,
  C_BLUE,
  C_BORDER,
  C_DIM,
  C_HEADER,
  C_MINT,
  C_MINT_DARK,
  C_MUTED,
  C_ON_MINT,
  C_RED,
  C_SURFACE,
  C_SURFACE_2,
  C_TEXT
} from '../common/Theme';

@Entry
@Component
struct RuleEdit {
  @State loading: boolean = true;
  @State editing: boolean = false;
  @State ruleId: string = '';
  @State ruleName: string = '';
  @State ruleEnabled: boolean = true;
  @State priority: number = 5;
  @State matchMode: MatchMode = MatchMode.ALL;

  @State cond1Metric: MetricKey = MetricKey.TEMPERATURE;
  @State cond1Op: CompareOp = CompareOp.GTE;
  @State cond1Value: number = 30;
  @State useCond2: boolean = false;
  @State cond2Metric: MetricKey = MetricKey.HUMIDITY;
  @State cond2Op: CompareOp = CompareOp.GTE;
  @State cond2Value: number = 70;

  @State act1Device: DeviceKind = DeviceKind.AC;
  @State act1On: boolean = true;
  @State act1Level: number = 26;
  @State useAct2: boolean = false;
  @State act2Device: DeviceKind = DeviceKind.FAN;
  @State act2On: boolean = true;
  @State act2Level: number = 2;

  @State errorText: string = '';
  @State saving: boolean = false;
  @State showDeleteConfirm: boolean = false;

  private storage: LabStorage = new LabStorage();
  // 正常编辑只更新基础快照，回退到默认配置时仍按原流程重置记录。
  private resetLogsOnSave: boolean = true;
  private state: LabState = createDefaultState();

  aboutToAppear(): void {
    this.initEditor();
  }

  private async initEditor(): Promise<void> {
    try {
      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      await this.storage.init(context);
      const outcome = await this.storage.load(false);
      this.resetLogsOnSave = !outcome.restored;
      this.state = outcome.state;
      const stored: string | undefined = AppStorage.get<string>('linklabEditingRuleId');
      const editId: string = stored === undefined ? '' : stored;
      if (editId.length > 0) {
        const found: Rule | null = findRule(this.state.rules, editId);
        if (found !== null) {
          this.editing = true;
          this.ruleId = found.id;
          this.fillFromRule(found);
        } else {
          this.prepareNew();
          this.errorText = '没有找到原规则，已切换为新建模式';
        }
      } else {
        this.prepareNew();
      }
    } catch (error) {
      this.prepareNew();
      this.errorText = '读取本机规则失败，请返回重试';
    } finally {
      this.loading = false;
    }
  }

  private prepareNew(): void {
    this.editing = false;
    this.ruleId = nextRuleId(this.state.rules);
    this.ruleName = '';
    this.ruleEnabled = true;
    this.priority = 5;
    this.matchMode = MatchMode.ALL;
    this.cond1Metric = MetricKey.TEMPERATURE;
    this.cond1Op = CompareOp.GTE;
    this.cond1Value = 30;
    this.useCond2 = false;
    this.cond2Metric = MetricKey.HUMIDITY;
    this.cond2Op = CompareOp.GTE;
    this.cond2Value = 70;
    this.act1Device = DeviceKind.AC;
    this.act1On = true;
    this.act1Level = 26;
    this.useAct2 = false;
    this.act2Device = DeviceKind.FAN;
    this.act2On = true;
    this.act2Level = 2;
    this.errorText = '';
  }

  private fillFromRule(rule: Rule): void {
    this.ruleName = rule.name;
    this.ruleEnabled = rule.enabled;
    this.priority = rule.priority;
    this.matchMode = rule.matchMode;
    this.useCond2 = rule.conditions.length > 1;
    if (rule.conditions.length > 0) {
      this.cond1Metric = rule.conditions[0].metric;
      this.cond1Op = rule.conditions[0].op;
      this.cond1Value = rule.conditions[0].value;
    }
    if (rule.conditions.length > 1) {
      this.cond2Metric = rule.conditions[1].metric;
      this.cond2Op = rule.conditions[1].op;
      this.cond2Value = rule.conditions[1].value;
    }
    this.useAct2 = rule.actions.length > 1;
    if (rule.actions.length > 0) {
      this.act1Device = rule.actions[0].device;
      this.act1On = rule.actions[0].on;
      this.act1Level = rule.actions[0].level;
    }
    if (rule.actions.length > 1) {
      this.act2Device = rule.actions[1].device;
      this.act2On = rule.actions[1].on;
      this.act2Level = rule.actions[1].level;
    }
  }

  private condMetricAt(slot: number): MetricKey {
    return slot === 1 ? this.cond1Metric : this.cond2Metric;
  }

  private condOpAt(slot: number): CompareOp {
    return slot === 1 ? this.cond1Op : this.cond2Op;
  }

  private condValueAt(slot: number): number {
    return slot === 1 ? this.cond1Value : this.cond2Value;
  }

  private normalizeCondValue(metric: MetricKey, raw: number): number {
    const meta: MetricMeta = metricMeta(metric);
    let value: number = Number.isFinite(raw) ? raw : meta.min;
    if (value < meta.min) {
      value = meta.min;
    }
    if (value > meta.max) {
      value = meta.max;
    }
    value = meta.min + Math.round((value - meta.min) / meta.step) * meta.step;
    return Number(value.toFixed(meta.decimals));
  }

  private setCondMetric(slot: number, metric: MetricKey): void {
    const nextValue: number = this.normalizeCondValue(metric, this.condValueAt(slot));
    if (slot === 1) {
      this.cond1Metric = metric;
      this.cond1Value = nextValue;
    } else {
      this.cond2Metric = metric;
      this.cond2Value = nextValue;
    }
    this.errorText = '';
  }

  private setCondOp(slot: number, op: CompareOp): void {
    if (slot === 1) {
      this.cond1Op = op;
    } else {
      this.cond2Op = op;
    }
    this.errorText = '';
  }

  private setCondValue(slot: number, raw: number): void {
    const value: number = this.normalizeCondValue(this.condMetricAt(slot), raw);
    if (slot === 1) {
      this.cond1Value = value;
    } else {
      this.cond2Value = value;
    }
    this.errorText = '';
  }

  private addSecondCondition(): void {
    this.useCond2 = true;
    this.cond2Value = this.normalizeCondValue(this.cond2Metric, this.cond2Value);
    this.errorText = '';
  }

  private removeSecondCondition(): void {
    this.useCond2 = false;
    this.errorText = '';
  }

  private actionDeviceAt(slot: number): DeviceKind {
    return slot === 1 ? this.act1Device : this.act2Device;
  }

  private actionOnAt(slot: number): boolean {
    return slot === 1 ? this.act1On : this.act2On;
  }

  private actionLevelAt(slot: number): number {
    return slot === 1 ? this.act1Level : this.act2Level;
  }

  private defaultLevel(kind: DeviceKind): number {
    switch (kind) {
      case DeviceKind.LIGHT:
        return 30;
      case DeviceKind.AC:
        return 26;
      case DeviceKind.FAN:
        return 2;
      case DeviceKind.PURIFIER:
        return 2;
      default:
        return 2;
    }
  }

  private normalizeActionLevel(kind: DeviceKind, raw: number): number {
    const meta: DeviceMeta = deviceMeta(kind);
    let value: number = Number.isFinite(raw) ? raw : meta.minLevel;
    if (value < meta.minLevel) {
      value = meta.minLevel;
    }
    if (value > meta.maxLevel) {
      value = meta.maxLevel;
    }
    value = meta.minLevel + Math.round((value - meta.minLevel) / meta.step) * meta.step;
    return value;
  }

  private setActionDevice(slot: number, kind: DeviceKind): void {
    const currentLevel: number = this.actionLevelAt(slot);
    const oldMeta: DeviceMeta = deviceMeta(this.actionDeviceAt(slot));
    let nextLevel: number = currentLevel;
    if (currentLevel < deviceMeta(kind).minLevel || currentLevel > deviceMeta(kind).maxLevel ||
      !Number.isInteger(currentLevel / oldMeta.step) || !Number.isInteger(currentLevel / deviceMeta(kind).step)) {
      // 换设备后旧档位越界或不在新步长上时，改用新设备的默认档位。
      const candidate: number = this.normalizeActionLevel(kind, currentLevel);
      nextLevel = candidate === currentLevel ? candidate : this.defaultLevel(kind);
      if (currentLevel < deviceMeta(kind).minLevel || currentLevel > deviceMeta(kind).maxLevel) {
        nextLevel = this.defaultLevel(kind);
      }
    }
    if (slot === 1) {
      this.act1Device = kind;
      this.act1Level = this.normalizeActionLevel(kind, nextLevel);
    } else {
      this.act2Device = kind;
      this.act2Level = this.normalizeActionLevel(kind, nextLevel);
    }
    this.errorText = '';
  }

  private setActionOn(slot: number, on: boolean): void {
    if (slot === 1) {
      this.act1On = on;
    } else {
      this.act2On = on;
    }
    this.errorText = '';
  }

  private setActionLevel(slot: number, raw: number): void {
    const level: number = this.normalizeActionLevel(this.actionDeviceAt(slot), raw);
    if (slot === 1) {
      this.act1Level = level;
    } else {
      this.act2Level = level;
    }
    this.errorText = '';
  }

  private addSecondAction(): void {
    this.useAct2 = true;
    if (this.act2Device === this.act1Device) {
      const choice: DeviceKind = this.act1Device === DeviceKind.FAN ? DeviceKind.LIGHT : DeviceKind.FAN;
      this.act2Device = choice;
      this.act2Level = this.defaultLevel(choice);
    }
    this.act2Level = this.normalizeActionLevel(this.act2Device, this.act2Level);
    this.errorText = '';
  }

  private removeSecondAction(): void {
    this.useAct2 = false;
    this.errorText = '';
  }

  private buildDraftRule(): Rule {
    const conditions: Condition[] = [{
      metric: this.cond1Metric,
      op: this.cond1Op,
      value: this.cond1Value
    }];
    if (this.useCond2) {
      conditions.push({ metric: this.cond2Metric, op: this.cond2Op, value: this.cond2Value });
    }
    const actions: DeviceAction[] = [{
      device: this.act1Device,
      on: this.act1On,
      level: this.act1Level
    }];
    if (this.useAct2) {
      actions.push({ device: this.act2Device, on: this.act2On, level: this.act2Level });
    }
    return {
      id: this.editing ? this.ruleId : nextRuleId(this.state.rules),
      name: this.ruleName.trim(),
      enabled: this.ruleEnabled,
      priority: this.priority,
      matchMode: this.useCond2 ? this.matchMode : MatchMode.ALL,
      conditions: conditions,
      actions: actions
    };
  }

  private async saveEditing(): Promise<void> {
    if (this.saving) {
      return;
    }
    const draft: Rule = this.buildDraftRule();
    const invalid: string = validateRule(draft);
    if (invalid.length > 0) {
      this.errorText = invalid;
      return;
    }
    if (hasDuplicateRuleName(this.state.rules, draft.name, this.editing ? this.ruleId : '')) {
      this.errorText = '已存在同名规则，请换一个名称';
      return;
    }
    this.saving = true;
    try {
      const next: LabState = cloneState(this.state);
      next.lastSavedAt = Date.now();
      if (this.editing) {
        let replaced: boolean = false;
        for (let i = 0; i < next.rules.length; i++) {
          if (next.rules[i].id === this.ruleId) {
            next.rules[i] = draft;
            replaced = true;
          }
        }
        if (!replaced) {
          next.rules.push(draft);
        }
      } else {
        next.rules.push(draft);
      }
      const result = await this.storage.save(next, this.resetLogsOnSave);
      if (result.ok) {
        this.state = next;
        router.back();
      } else {
        this.errorText = result.message;
      }
    } finally {
      this.saving = false;
    }
  }

  private async deleteRule(): Promise<void> {
    if (!this.editing || this.saving) {
      return;
    }
    this.saving = true;
    try {
      const next: LabState = cloneState(this.state);
      const remaining: Rule[] = [];
      for (let i = 0; i < next.rules.length; i++) {
        if (next.rules[i].id !== this.ruleId) {
          remaining.push(next.rules[i]);
        }
      }
      next.rules = remaining;
      next.lastSavedAt = Date.now();
      const result = await this.storage.save(next, this.resetLogsOnSave);
      if (result.ok) {
        this.state = next;
        router.back();
      } else {
        this.errorText = result.message;
        this.showDeleteConfirm = false;
      }
    } finally {
      this.saving = false;
    }
  }

  @Builder
  topBar() {
    Row({ space: 8 }) {
      Button('‹ 返回')
        .height(34)
        .fontSize(12)
        .fontColor(C_MINT)
        .backgroundColor(C_SURFACE_2)
        .borderRadius(10)
        .padding({ left: 10, right: 10 })
        .onClick(() => {
          router.back();
        })
      Text(this.editing ? '编辑规则' : '新建规则')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(C_TEXT)
      Blank()
      Text(this.editing ? this.ruleId : this.ruleId)
        .fontSize(11)
        .fontColor(C_DIM)
    }
    .width('100%')
    .padding({ left: 14, right: 16, top: 10, bottom: 10 })
    .backgroundColor(C_HEADER)
    .border({ width: { bottom: 1 }, color: C_BORDER })
  }

  @Builder
  conditionEditor(slot: number) {
    Column({ space: 8 }) {
      Row() {
        Text('条件 ' + slot.toString())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(C_MINT)
        Blank()
        Text('阈值 ' + formatNumber(this.condValueAt(slot), metricMeta(this.condMetricAt(slot)).decimals) +
          metricMeta(this.condMetricAt(slot)).unit)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(C_MINT)
        if (slot === 2) {
          Text('  移除')
            .fontSize(11)
            .fontColor(C_RED)
            .onClick(() => {
              this.removeSecondCondition();
            })
        }
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(METRICS, (meta: MetricMeta) => {
          Text(meta.name)
            .fontSize(12)
            .fontColor(this.condMetricAt(slot) === meta.key ? C_ON_MINT : C_MUTED)
            .backgroundColor(this.condMetricAt(slot) === meta.key ? C_MINT : C_SURFACE_2)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(9)
            .margin({ right: 6, bottom: 6 })
            .onClick(() => {
              this.setCondMetric(slot, meta.key);
            })
        }, (meta: MetricMeta) => meta.key)
      }
      .width('100%')

      Row({ space: 6 }) {
        ForEach(OP_OPTIONS, (op: CompareOp) => {
          Text(compareSymbol(op))
            .fontSize(16)
            .fontColor(this.condOpAt(slot) === op ? C_ON_MINT : C_TEXT)
            .backgroundColor(this.condOpAt(slot) === op ? C_MINT : C_SURFACE_2)
            .width(46)
            .height(34)
            .textAlign(TextAlign.Center)
            .borderRadius(9)
            .onClick(() => {
              this.setCondOp(slot, op);
            })
        }, (op: CompareOp) => op)
      }
      .width('100%')

      Slider({
        value: this.condValueAt(slot),
        min: metricMeta(this.condMetricAt(slot)).min,
        max: metricMeta(this.condMetricAt(slot)).max,
        step: metricMeta(this.condMetricAt(slot)).step
      })
        .width('100%')
        .selectedColor(C_MINT)
        .trackColor('#1B3148')
        .blockColor(C_MINT)
        .trackThickness(3)
        .onChange((value: number) => {
          this.setCondValue(slot, value);
        })

      Text('命中条件：' + describeCondition({
        metric: this.condMetricAt(slot),
        op: this.condOpAt(slot),
        value: this.condValueAt(slot)
      }))
        .fontSize(10)
        .fontColor(C_MUTED)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#0C1828')
    .borderRadius(12)
    .border({ width: 1, color: C_BORDER })
  }

  @Builder
  actionEditor(slot: number) {
    Column({ space: 8 }) {
      Row() {
        Text('动作 ' + slot.toString())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(C_AMBER)
        Blank()
        if (slot === 2) {
          Text('移除')
            .fontSize(11)
            .fontColor(C_RED)
            .onClick(() => {
              this.removeSecondAction();
            })
        }
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(DEVICE_METAS, (meta: DeviceMeta) => {
          Text(meta.name)
            .fontSize(12)
            .fontColor(this.actionDeviceAt(slot) === meta.kind ? '#161006' : C_MUTED)
            .backgroundColor(this.actionDeviceAt(slot) === meta.kind ? meta.accent : C_SURFACE_2)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .borderRadius(9)
            .margin({ right: 6, bottom: 6 })
            .onClick(() => {
              this.setActionDevice(slot, meta.kind);
            })
        }, (meta: DeviceMeta) => meta.kind)
      }
      .width('100%')

      Row() {
        Text('目标状态')
          .fontSize(12)
          .fontColor(C_TEXT)
        Text('  ' + (this.actionOnAt(slot) ? '开启' : '关闭'))
          .fontSize(12)
          .fontColor(this.actionOnAt(slot) ? C_MINT : C_DIM)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.actionOnAt(slot) })
          .selectedColor(C_MINT)
          .onChange((isOn: boolean) => {
            this.setActionOn(slot, isOn);
          })
      }
      .width('100%')

      if (this.actionOnAt(slot)) {
        Row() {
          Text(deviceMeta(this.actionDeviceAt(slot)).levelLabel)
            .fontSize(11)
            .fontColor(C_MUTED)
          Blank()
          Text(this.actionLevelAt(slot).toString() + deviceMeta(this.actionDeviceAt(slot)).unit)
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(C_AMBER)
        }
        .width('100%')

        Slider({
          value: this.actionLevelAt(slot),
          min: deviceMeta(this.actionDeviceAt(slot)).minLevel,
          max: deviceMeta(this.actionDeviceAt(slot)).maxLevel,
          step: deviceMeta(this.actionDeviceAt(slot)).step
        })
          .width('100%')
          .selectedColor(C_AMBER)
          .trackColor('#3D2E12')
          .blockColor(C_AMBER)
          .trackThickness(3)
          .onChange((value: number) => {
            this.setActionLevel(slot, value);
          })
      } else {
        Text('关闭时保留上次档位（' + this.actionLevelAt(slot).toString() +
          deviceMeta(this.actionDeviceAt(slot)).unit + '）')
          .fontSize(10)
          .fontColor(C_DIM)
          .width('100%')
      }

      Text('动作预览：' + deviceMeta(this.actionDeviceAt(slot)).name + ' → ' +
        (this.actionOnAt(slot)
          ? deviceStateText(this.actionDeviceAt(slot), true, this.actionLevelAt(slot))
          : '关闭'))
        .fontSize(10)
        .fontColor(C_MUTED)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#0C1828')
    .borderRadius(12)
    .border({ width: 1, color: C_BORDER })
  }

  @Builder
  basicsCard() {
    Column({ space: 10 }) {
      Text('基本信息')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(C_MINT)
        .width('100%')
      Text('规则名称（' + this.ruleName.length.toString() + '/' + MAX_RULE_NAME_LENGTH.toString() + '）')
        .fontSize(11)
        .fontColor(C_MUTED)
        .width('100%')
      TextInput({ text: this.ruleName, placeholder: '例如：高温制冷' })
        .width('100%')
        .height(46)
        .fontSize(15)
        .fontColor(C_TEXT)
        .placeholderColor(C_DIM)
        .backgroundColor('#0C1828')
        .borderRadius(12)
        .border({ width: 1, color: C_BORDER })
        .onChange((value: string) => {
          this.ruleName = value;
          this.errorText = '';
        })
      Row() {
        Text('启用此规则')
          .fontSize(13)
          .fontColor(C_TEXT)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.ruleEnabled })
          .selectedColor(C_MINT)
          .onChange((isOn: boolean) => {
            this.ruleEnabled = isOn;
          })
      }
      .width('100%')

      Row() {
        Text('优先级')
          .fontSize(12)
          .fontColor(C_TEXT)
        Blank()
        Text('P' + this.priority.toString() + (this.priority >= 9 ? ' · 最高档' : ''))
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(C_AMBER)
      }
      .width('100%')

      Slider({ value: this.priority, min: 1, max: 10, step: 1 })
        .width('100%')
        .selectedColor(C_AMBER)
        .trackColor('#3D2E12')
        .blockColor(C_AMBER)
        .trackThickness(3)
        .onChange((value: number) => {
          this.priority = value;
          this.errorText = '';
        })
      Text('数值越大优先级越高。冲突时高优先级胜出；同优先级时规则编号小者先执行。')
        .fontSize(10)
        .fontColor(C_DIM)
        .lineHeight(15)
        .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(C_SURFACE)
    .border({ width: 1, color: C_BORDER })
  }

  @Builder
  conditionsCard() {
    Column({ space: 10 }) {
      Row() {
        Text('触发条件')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(C_MINT)
        Blank()
        Text('1～2 个条件')
          .fontSize(10)
          .fontColor(C_DIM)
      }
      .width('100%')

      this.conditionEditor(1)
      if (this.useCond2) {
        this.conditionEditor(2)
        Row({ space: 8 }) {
          Text('两个条件之间')
            .fontSize(11)
            .fontColor(C_MUTED)
          Blank()
          Text('全部满足 AND')
            .fontSize(11)
            .fontColor(this.matchMode === MatchMode.ALL ? C_ON_MINT : C_MUTED)
            .backgroundColor(this.matchMode === MatchMode.ALL ? C_MINT : C_SURFACE_2)
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .borderRadius(8)
            .onClick(() => {
              this.matchMode = MatchMode.ALL;
            })
          Text('任一满足 OR')
            .fontSize(11)
            .fontColor(this.matchMode === MatchMode.ANY ? C_ON_MINT : C_MUTED)
            .backgroundColor(this.matchMode === MatchMode.ANY ? C_MINT : C_SURFACE_2)
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .borderRadius(8)
            .onClick(() => {
              this.matchMode = MatchMode.ANY;
            })
        }
        .width('100%')
      } else {
        Button('＋ 添加第二个条件')
          .width('100%')
          .height(40)
          .fontSize(13)
          .fontColor(C_MINT)
          .backgroundColor(C_SURFACE_2)
          .borderRadius(10)
          .onClick(() => {
            this.addSecondCondition();
          })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(C_SURFACE)
    .border({ width: 1, color: C_BORDER })
  }

  @Builder
  actionsCard() {
    Column({ space: 10 }) {
      Row() {
        Text('执行动作')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(C_AMBER)
        Blank()
        Text('1～2 个动作')
          .fontSize(10)
          .fontColor(C_DIM)
      }
      .width('100%')

      this.actionEditor(1)
      if (this.useAct2) {
        this.actionEditor(2)
      } else {
        Button('＋ 添加第二个动作')
          .width('100%')
          .height(40)
          .fontSize(13)
          .fontColor(C_AMBER)
          .backgroundColor(C_SURFACE_2)
          .borderRadius(10)
          .onClick(() => {
            this.addSecondAction();
          })
      }
      Text('同一规则不能对同一设备重复设置动作；关闭动作也会记录在回执与记录中。')
        .fontSize(10)
        .fontColor(C_DIM)
        .lineHeight(15)
        .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(C_SURFACE)
    .border({ width: 1, color: C_BORDER })
  }

  @Builder
  errorBanner() {
    Row({ space: 6 }) {
      Text('!')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(C_RED)
      Text(this.errorText)
        .fontSize(12)
        .fontColor('#FECDD3')
        .lineHeight(18)
        .layoutWeight(1)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#2B1822')
    .borderRadius(12)
    .border({ width: 1, color: '#6B2737' })
  }

  @Builder
  footerButtons() {
    Column({ space: 10 }) {
      if (this.errorText.length > 0) {
        this.errorBanner()
      }
      Button(this.saving ? '正在保存…' : '保存规则')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(C_ON_MINT)
        .backgroundColor(C_MINT)
        .borderRadius(14)
        .enabled(!this.saving)
        .onClick(() => {
          this.saveEditing();
        })
      Button('取消并返回')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor(C_MUTED)
        .backgroundColor(C_SURFACE_2)
        .borderRadius(12)
        .onClick(() => {
          router.back();
        })

      if (this.editing) {
        if (!this.showDeleteConfirm) {
          Button('删除这条规则')
            .width('100%')
            .height(44)
            .fontSize(13)
            .fontColor(C_RED)
            .backgroundColor('#2B1822')
            .borderRadius(12)
            .onClick(() => {
              this.showDeleteConfirm = true;
            })
        } else {
          Column({ space: 8 }) {
            Text('确认删除规则 ' + this.ruleId + '「' + this.ruleName + '」？删除后不可恢复。')
              .fontSize(12)
              .fontColor(C_AMBER)
              .lineHeight(18)
              .width('100%')
            Row({ space: 8 }) {
              Button('取消')
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontColor(C_TEXT)
                .backgroundColor(C_SURFACE_2)
                .borderRadius(10)
                .onClick(() => {
                  this.showDeleteConfirm = false;
                })
              Button(this.saving ? '删除中…' : '确认删除')
                .layoutWeight(1)
                .height(40)
                .fontSize(13)
                .fontColor(C_BG)
                .backgroundColor(C_RED)
                .borderRadius(10)
                .enabled(!this.saving)
                .onClick(() => {
                  this.deleteRule();
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#241C0E')
          .borderRadius(12)
          .border({ width: 1, color: '#5C4616' })
        }
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      this.topBar()
      if (this.loading) {
        Column({ space: 12 }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(C_MINT)
          Text('正在读取规则…')
            .fontSize(13)
            .fontColor(C_MUTED)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 12 }) {
            this.basicsCard()
            this.conditionsCard()
            this.actionsCard()
            this.footerButtons()
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 28 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(C_BG)
  }
}
