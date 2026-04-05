<script setup>
import { computed, ref, watch } from "vue";
import { getAddress } from "ethers";

const props = defineProps({
  dashboardData: {
    type: Object,
    default: () => ({
      overview: {},
      members: [],
      contexts: [],
      activityFeed: [],
      policyHistory: [],
      latestExecution: null
    })
  },
  selectedContextId: {
    type: Number,
    default: 0
  },
  policyVersion: {
    type: Number,
    default: 0
  },
  policyText: {
    type: String,
    default: ""
  },
  governanceAddress: {
    type: String,
    default: ""
  },
  account: {
    type: String,
    default: ""
  },
  networkName: {
    type: String,
    default: ""
  },
  chainId: {
    type: Number,
    default: 0
  },
  loading: {
    type: Boolean,
    default: false
  }
});

const emit = defineEmits(["select-context", "refresh"]);

const statusLabels = ["组队中", "组内选举中", "提案投票中", "已完成"];
const typeLabels = ["代表选举", "提案表决"];
const eventFilter = ref("all");
const traceTarget = ref("");
const dashboardSection = ref("overview");

const sectionItems = [
  { id: "overview", label: "总览", hint: "核心指标与执行证明" },
  { id: "graph", label: "事项关系", hint: "父子事项与层级浏览" },
  { id: "process", label: "过程追踪", hint: "当前事项的流程快照" },
  { id: "trace", label: "地址追踪", hint: "单地址身份变化" },
  { id: "events", label: "事件流", hint: "链上时间线" },
  { id: "policy", label: "政策历史", hint: "GovernedBox 版本记录" }
];

watch(
  () => props.account,
  (value) => {
    if (value && !traceTarget.value) {
      traceTarget.value = value;
    }
  },
  { immediate: true }
);

const activeContext = computed(
  () =>
    props.dashboardData.contexts.find((item) => item.id === props.selectedContextId) ||
    props.dashboardData.contexts[0] ||
    null
);

const logicNodes = computed(() => {
  const contexts = props.dashboardData.contexts || [];
  const groupedParticipants = contexts.reduce(
    (sum, context) => sum + (context.groupedParticipantCount || 0),
    0
  );
  const representativeCount = contexts.reduce(
    (sum, context) => sum + (context.representatives?.length || 0),
    0
  );

  return [
    {
      label: "全局成员",
      value: props.dashboardData.members.length,
      hint: "MemberRegistry"
    },
    {
      label: "事项参与",
      value: contexts.reduce((sum, context) => sum + context.participantCount, 0),
      hint: "ContextParticipants"
    },
    {
      label: "已完成分组",
      value: groupedParticipants,
      hint: "groupId > 0"
    },
    {
      label: "事项代表",
      value: representativeCount,
      hint: "Representatives"
    },
    {
      label: "子事项",
      value: contexts.filter((context) => context.parentContextId > 0).length,
      hint: "parentContextId"
    },
    {
      label: "政策版本",
      value: props.policyVersion,
      hint: "GovernedBox"
    }
  ];
});

const contextForest = computed(() => {
  const contexts = props.dashboardData.contexts || [];
  if (!contexts.length) {
    return [];
  }

  const index = new Map(contexts.map((item) => [item.id, item]));
  const childrenByParent = new Map();

  for (const context of contexts) {
    const parentId =
      context.parentContextId && index.has(context.parentContextId)
        ? context.parentContextId
        : 0;
    if (!childrenByParent.has(parentId)) {
      childrenByParent.set(parentId, []);
    }
    childrenByParent.get(parentId).push(context);
  }

  for (const entries of childrenByParent.values()) {
    entries.sort((left, right) => left.id - right.id);
  }

  const roots = childrenByParent.get(0) || [];

  return roots.map((root) => {
    const columns = [];
    let totalNodes = 0;

    function walk(node, depth) {
      totalNodes += 1;
      if (!columns[depth]) {
        columns[depth] = {
          depth,
          items: []
        };
      }
      columns[depth].items.push(node);

      const children = childrenByParent.get(node.id) || [];
      for (const child of children) {
        walk(child, depth + 1);
      }
    }

    walk(root, 0);

    return {
      root,
      totalNodes,
      columns: columns.filter(Boolean)
    };
  });
});

const contextSteps = computed(() => {
  if (!activeContext.value) {
    return [];
  }

  if (activeContext.value.type === 0) {
    const expectedVotes = activeContext.value.groups.reduce(
      (sum, group) => sum + group.memberCount,
      0
    );

    return [
      {
        label: "事项创建",
        state: "done",
        meta: `已创建事项 #${activeContext.value.id}`
      },
      {
        label: "自由组队",
        state: activeContext.value.groupedParticipantCount === activeContext.value.participantCount ? "done" : "live",
        meta: `${activeContext.value.groupedParticipantCount}/${activeContext.value.participantCount} 已入组`
      },
      {
        label: "锁定小组",
        state: activeContext.value.status >= 1 ? "done" : "pending",
        meta: activeContext.value.status >= 1 ? "已进入组内选举" : "等待管理员锁组"
      },
      {
        label: "组内代表投票",
        state: expectedVotes > 0 && activeContext.value.totalElectionVotes === expectedVotes ? "done" : "live",
        meta: `${activeContext.value.totalElectionVotes}/${expectedVotes} 已投票`
      },
      {
        label: "确认各组代表",
        state:
          activeContext.value.electedGroupCount === activeContext.value.groupCount &&
          activeContext.value.groupCount > 0
            ? "done"
            : "live",
        meta: `${activeContext.value.electedGroupCount}/${activeContext.value.groupCount} 已确认`
      },
      {
        label: "下一层或结束",
        state: activeContext.value.status === 3 ? "done" : "pending",
        meta: activeContext.value.children.length
          ? `已派生 ${activeContext.value.children.length} 个子事项`
          : activeContext.value.status === 3
            ? "当前事项已闭环"
            : "等待代表确认完成"
      }
    ];
  }

  const totalVotes = activeContext.value.proposal?.totalVotes || 0;
  return [
    {
      label: "参与者写入事项",
      state: "done",
      meta: `${activeContext.value.participantCount} 个地址具备当前事项资格`
    },
    {
      label: "创建提案",
      state: activeContext.value.proposal ? "done" : "pending",
      meta: activeContext.value.proposal ? activeContext.value.proposal.title : "当前还没有提案"
    },
    {
      label: "事项内投票",
      state:
        activeContext.value.proposal && totalVotes === activeContext.value.participantCount ? "done" : "live",
      meta: `${totalVotes}/${activeContext.value.participantCount} 已投票`
    },
    {
      label: "执行提案",
      state: activeContext.value.proposal?.executed ? "done" : "pending",
      meta: activeContext.value.proposal?.executed ? "提案已执行" : "等待满足执行条件"
    },
    {
      label: "落链写入 GovernedBox",
      state: activeContext.value.proposal?.executed ? "done" : "pending",
      meta: activeContext.value.proposal?.executed
        ? `政策版本已推进到 ${props.policyVersion}`
        : "尚未更新政策状态"
    }
  ];
});

const filteredActivity = computed(() => {
  const groups = {
    context: new Set([
      "context-created",
      "child-context-created",
      "group-created",
      "group-joined",
      "groups-locked",
      "context-completed"
    ]),
    representative: new Set(["representative-vote", "representative-finalized"]),
    proposal: new Set(["proposal-created", "proposal-vote", "proposal-executed", "policy-updated"])
  };

  return props.dashboardData.activityFeed.filter((item) => {
    if (eventFilter.value === "all") {
      return true;
    }

    return groups[eventFilter.value]?.has(item.type);
  });
});

const normalizedTraceAddress = computed(() => {
  const value = traceTarget.value.trim();
  if (!value) {
    return props.account || "";
  }

  try {
    return getAddress(value);
  } catch {
    return "";
  }
});

const traceError = computed(() => {
  return traceTarget.value.trim() && !normalizedTraceAddress.value ? "请输入合法的地址格式。" : "";
});

const traceProfile = computed(() => {
  const target = normalizedTraceAddress.value;
  if (!target) {
    return null;
  }

  const lowerTarget = target.toLowerCase();
  const isMember = props.dashboardData.members.some((item) => item.toLowerCase() === lowerTarget);
  const relatedContexts = props.dashboardData.contexts
    .map((context) => {
      const participantState = context.participantStates.find(
        (item) => item.address.toLowerCase() === lowerTarget
      );
      const isCreator = context.creator.toLowerCase() === lowerTarget;
      const isRepresentative = context.representatives.some(
        (item) => item.toLowerCase() === lowerTarget
      );
      const proposalCreator = context.proposal?.proposer?.toLowerCase() === lowerTarget;

      if (!participantState && !isCreator && !isRepresentative && !proposalCreator) {
        return null;
      }

      return {
        id: context.id,
        name: context.name,
        type: context.type,
        status: context.status,
        isCreator,
        isParticipant: Boolean(participantState?.isParticipant),
        groupId: participantState?.groupId || 0,
        isRepresentative,
        hasVoted: participantState?.hasVoted || false,
        proposalCreator
      };
    })
    .filter(Boolean);

  return {
    address: target,
    isMember,
    relatedContexts,
    representativeCount: relatedContexts.filter((item) => item.isRepresentative).length,
    votedCount: relatedContexts.filter((item) => item.hasVoted).length,
    createdCount: relatedContexts.filter((item) => item.isCreator || item.proposalCreator).length
  };
});

function shortAddress(value) {
  if (!value) {
    return "-";
  }

  return `${value.slice(0, 6)}...${value.slice(-4)}`;
}

function formatDateTime(value) {
  if (!value) {
    return "待写入";
  }

  return new Intl.DateTimeFormat("zh-CN", {
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit"
  }).format(value);
}

function formatPercent(value, total) {
  if (!total) {
    return "0%";
  }

  return `${Math.round((value / total) * 100)}%`;
}
</script>

<template>
  <section class="dashboard-shell">
    <section class="dashboard-layout">
      <aside class="card dashboard-sidebar">
        <div class="dashboard-sidebar-header">
          <p class="dashboard-eyebrow">On-chain governance monitor</p>
          <h2>监控控制台</h2>
          <p class="muted">
            固定左侧导航，右侧按任务切换工作区。这样事项越多，也不会把整页越拉越长。
          </p>
        </div>

        <div class="dashboard-sidebar-status">
          <span class="tag">网络 {{ networkName || "-" }}</span>
          <span class="tag">Chain ID {{ chainId || "-" }}</span>
          <span class="tag">账户 {{ shortAddress(account) }}</span>
          <span class="tag">治理入口 {{ shortAddress(governanceAddress) }}</span>
        </div>

        <nav class="dashboard-nav">
          <button
            v-for="item in sectionItems"
            :key="item.id"
            type="button"
            class="dashboard-nav-item"
            :class="{ active: dashboardSection === item.id }"
            @click="dashboardSection = item.id"
          >
            <strong>{{ item.label }}</strong>
            <span>{{ item.hint }}</span>
          </button>
        </nav>

        <div class="dashboard-sidebar-footer">
          <button class="ghost" type="button" :disabled="loading || !account" @click="emit('refresh')">
            {{ loading ? "链上刷新中" : "刷新链上快照" }}
          </button>
        </div>

        <div v-if="props.dashboardData.contexts.length" class="dashboard-sidebar-contexts">
          <div class="dashboard-sidebar-title">事项快速切换</div>
          <div class="dashboard-mini-context-list">
            <button
              v-for="item in props.dashboardData.contexts"
              :key="item.id"
              type="button"
              class="dashboard-mini-context"
              :class="{ active: activeContext && activeContext.id === item.id }"
              @click="emit('select-context', item.id)"
            >
              <span>#{{ item.id }}</span>
              <strong>{{ item.name }}</strong>
              <em>{{ statusLabels[item.status] }}</em>
            </button>
          </div>
        </div>
      </aside>

      <div class="dashboard-workspace">
        <div v-if="!account" class="card empty">
          请先连接钱包。连接后这里会显示链上成员、事项树、代表递进关系、提案执行结果和事件时间线。
        </div>

        <template v-else>
          <section class="card dashboard-workspace-header">
            <div>
              <h3>{{ sectionItems.find((item) => item.id === dashboardSection)?.label }}</h3>
              <p class="card-subtitle">
                {{ sectionItems.find((item) => item.id === dashboardSection)?.hint }}
              </p>
            </div>
            <div class="inline">
              <span class="tag">事项总数 {{ dashboardData.overview.totalContexts }}</span>
              <span class="tag">活跃事项 {{ dashboardData.overview.activeContexts }}</span>
              <span class="tag">政策版本 V{{ policyVersion }}</span>
            </div>
          </section>

          <section v-if="dashboardSection === 'overview'" class="dashboard-section-stack">
            <section class="dashboard-metrics">
              <article class="dashboard-metric-card">
                <span class="dashboard-metric-label">全局成员</span>
                <strong>{{ dashboardData.overview.totalMembers }}</strong>
                <span class="muted">MemberRegistry 中的已注册地址</span>
              </article>
              <article class="dashboard-metric-card">
                <span class="dashboard-metric-label">事项总数</span>
                <strong>{{ dashboardData.overview.totalContexts }}</strong>
                <span class="muted">{{ dashboardData.overview.activeContexts }} 个仍在推进</span>
              </article>
              <article class="dashboard-metric-card">
                <span class="dashboard-metric-label">代表选举 / 提案表决</span>
                <strong>{{ dashboardData.overview.electionContexts }} / {{ dashboardData.overview.proposalContexts }}</strong>
                <span class="muted">按事项类型拆分</span>
              </article>
              <article class="dashboard-metric-card">
                <span class="dashboard-metric-label">已完成事项</span>
                <strong>{{ dashboardData.overview.completedContexts }}</strong>
                <span class="muted">状态为 Completed</span>
              </article>
              <article class="dashboard-metric-card">
                <span class="dashboard-metric-label">最新区块</span>
                <strong>#{{ dashboardData.overview.latestBlock || "-" }}</strong>
                <span class="muted">{{ formatDateTime(dashboardData.overview.latestBlockTime) }}</span>
              </article>
              <article class="dashboard-metric-card dashboard-metric-spotlight">
                <span class="dashboard-metric-label">当前政策版本</span>
                <strong>V{{ policyVersion || 0 }}</strong>
                <span class="muted">{{ policyText || "暂无政策文本" }}</span>
              </article>
            </section>

            <section class="dashboard-grid">
              <article class="card">
                <div class="section-heading">
                  <div>
                    <h3>治理逻辑总览</h3>
                    <p class="card-subtitle">把“成员资格”如何转化为“事项身份资格”直观看出来。</p>
                  </div>
                </div>
                <div class="logic-flow">
                  <div v-for="node in logicNodes" :key="node.label" class="logic-node">
                    <span class="logic-node-label">{{ node.label }}</span>
                    <strong>{{ node.value }}</strong>
                    <span class="muted">{{ node.hint }}</span>
                  </div>
                </div>
              </article>

              <article class="card">
                <div class="section-heading">
                  <div>
                    <h3>执行证明</h3>
                    <p class="card-subtitle">把提案执行和结果落链串成一条可截图的证据链。</p>
                  </div>
                </div>
                <div v-if="dashboardData.latestExecution" class="stack">
                  <div class="inline">
                    <span class="tag good">事项 #{{ dashboardData.latestExecution.contextId }}</span>
                    <span class="tag">{{ dashboardData.latestExecution.contextName || "未命名事项" }}</span>
                  </div>
                  <strong>{{ dashboardData.latestExecution.proposalTitle || dashboardData.latestExecution.title }}</strong>
                  <p class="muted">{{ dashboardData.latestExecution.detail }}</p>
                  <div class="inline">
                    <span class="tag good">赞成 {{ dashboardData.latestExecution.yesVotes }}</span>
                    <span class="tag danger">反对 {{ dashboardData.latestExecution.noVotes }}</span>
                    <span class="tag">版本 V{{ policyVersion }}</span>
                  </div>
                  <div class="mono dashboard-hash">{{ dashboardData.latestExecution.txHash }}</div>
                </div>
                <div v-else class="empty">当前还没有执行过的提案，执行后这里会自动形成链上证据卡片。</div>
              </article>
            </section>
          </section>

          <section v-else-if="dashboardSection === 'graph'" class="dashboard-section-stack">
            <article class="card">
              <div class="section-heading">
                <div>
                  <h3>事项关系浏览器</h3>
                  <p class="card-subtitle">按根事项拆成多棵树，避免把不同链路混排到同一层。</p>
                </div>
              </div>
              <div v-if="!contextForest.length" class="empty">当前还没有事项关系可展示。</div>
              <div v-else class="forest-stack">
                <article
                  v-for="tree in contextForest"
                  :key="tree.root.id"
                  class="forest-tree"
                >
                  <div class="section-heading forest-tree-header">
                    <div>
                      <h4>根事项 #{{ tree.root.id }} · {{ tree.root.name }}</h4>
                      <p class="card-subtitle">这一组只展示从该根事项向下派生的链上事项。</p>
                    </div>
                    <div class="inline">
                      <span class="tag">{{ typeLabels[tree.root.type] }}</span>
                      <span class="tag">层级 {{ tree.columns.length }}</span>
                      <span class="tag">节点 {{ tree.totalNodes }}</span>
                    </div>
                  </div>

                  <div class="context-columns forest-columns">
                    <div v-for="column in tree.columns" :key="`${tree.root.id}-${column.depth}`" class="context-column">
                      <div class="dashboard-column-title">第 {{ column.depth + 1 }} 层事项</div>
                      <button
                        v-for="item in column.items"
                        :key="item.id"
                        type="button"
                        class="graph-node"
                        :class="{ active: activeContext && activeContext.id === item.id }"
                        @click="emit('select-context', item.id)"
                      >
                        <div class="inline">
                          <span class="tag">#{{ item.id }}</span>
                          <span class="tag">{{ typeLabels[item.type] }}</span>
                          <span class="tag" :class="item.status === 3 ? 'good' : 'warn'">{{ statusLabels[item.status] }}</span>
                        </div>
                        <strong>{{ item.name }}</strong>
                        <span class="muted">{{ item.parentContextId ? `父事项 #${item.parentContextId}` : "根事项" }}</span>
                        <span class="muted">参与者 {{ item.participantCount }} / 代表 {{ item.representatives.length }}</span>
                      </button>
                    </div>
                  </div>
                </article>
              </div>
            </article>
          </section>

          <section v-else-if="dashboardSection === 'process'" class="dashboard-section-stack">
            <article class="card">
              <div class="section-heading">
                <div>
                  <h3>过程追踪</h3>
                  <p class="card-subtitle">围绕当前选中事项展示流程状态与结构快照。</p>
                </div>
              </div>
              <div v-if="!activeContext" class="empty">请选择一个事项查看详细过程。</div>
              <div v-else class="stack">
                <div class="inline">
                  <span class="tag">#{{ activeContext.id }}</span>
                  <span class="tag">{{ typeLabels[activeContext.type] }}</span>
                  <span class="tag" :class="activeContext.status === 3 ? 'good' : 'warn'">{{ statusLabels[activeContext.status] }}</span>
                  <span class="tag">{{ activeContext.parentContextId ? `父事项 #${activeContext.parentContextId}` : "根事项" }}</span>
                </div>
                <h3>{{ activeContext.name }}</h3>
                <p class="muted">{{ activeContext.description }}</p>

                <div class="progress-steps">
                  <div v-for="step in contextSteps" :key="step.label" class="progress-step">
                    <span class="progress-dot" :class="step.state"></span>
                    <div class="stack">
                      <strong>{{ step.label }}</strong>
                      <span class="muted">{{ step.meta }}</span>
                    </div>
                  </div>
                </div>

                <div v-if="activeContext.type === 0" class="dashboard-structure-grid">
                  <article
                    v-for="group in activeContext.groups"
                    :key="group.id"
                    class="dashboard-structure-card"
                  >
                    <div class="inline">
                      <span class="tag">小组 #{{ group.id }}</span>
                      <span class="tag">{{ group.name }}</span>
                      <span class="tag" :class="group.locked ? 'warn' : ''">{{ group.locked ? "已锁定" : "未锁定" }}</span>
                    </div>
                    <div class="muted">成员 {{ group.memberCount }}，投票 {{ group.voteCount }}，完成率 {{ formatPercent(group.voteCount, group.memberCount) }}</div>
                    <div class="address-list">
                      <span v-for="member in group.members" :key="member" class="address-pill mono">{{ shortAddress(member) }}</span>
                    </div>
                    <div class="muted">
                      {{ group.representativeFinalized ? `代表：${shortAddress(group.representative)}` : "代表尚未确认" }}
                    </div>
                  </article>
                </div>

                <div v-else-if="activeContext.proposal" class="dashboard-structure-card">
                  <div class="inline">
                    <span class="tag">提案 #{{ activeContext.proposal.id }}</span>
                    <span class="tag" :class="activeContext.proposal.executed ? 'good' : 'warn'">
                      {{ activeContext.proposal.executed ? "已执行" : "待执行" }}
                    </span>
                  </div>
                  <strong>{{ activeContext.proposal.title }}</strong>
                  <p class="muted">{{ activeContext.proposal.description }}</p>
                  <div class="inline">
                    <span class="tag good">赞成 {{ activeContext.proposal.yesVotes }}</span>
                    <span class="tag danger">反对 {{ activeContext.proposal.noVotes }}</span>
                    <span class="tag">总投票 {{ activeContext.proposal.totalVotes }}</span>
                  </div>
                  <div class="muted">拟写入文本：{{ activeContext.proposal.proposedPolicyText }}</div>
                </div>
              </div>
            </article>
          </section>

          <section v-else-if="dashboardSection === 'trace'" class="dashboard-section-stack">
            <article class="card">
              <div class="section-heading">
                <div>
                  <h3>地址身份追踪</h3>
                  <p class="card-subtitle">输入任意地址，查看它在不同事项中的身份变化。</p>
                </div>
              </div>
              <div class="stack">
                <input v-model="traceTarget" placeholder="输入地址，默认追踪当前连接账户" />
                <div v-if="traceError" class="notice error">{{ traceError }}</div>
                <template v-else-if="traceProfile">
                  <div class="inline">
                    <span class="tag" :class="traceProfile.isMember ? 'good' : 'danger'">
                      {{ traceProfile.isMember ? "已注册成员" : "未注册成员" }}
                    </span>
                    <span class="tag">关联事项 {{ traceProfile.relatedContexts.length }}</span>
                    <span class="tag">代表身份 {{ traceProfile.representativeCount }}</span>
                    <span class="tag">已投票事项 {{ traceProfile.votedCount }}</span>
                    <span class="tag">创建记录 {{ traceProfile.createdCount }}</span>
                  </div>
                  <div class="mono dashboard-hash">{{ traceProfile.address }}</div>
                  <div v-if="traceProfile.relatedContexts.length" class="trace-context-list">
                    <article
                      v-for="item in traceProfile.relatedContexts"
                      :key="item.id"
                      class="trace-context-card"
                    >
                      <div class="inline">
                        <span class="tag">#{{ item.id }}</span>
                        <span class="tag">{{ typeLabels[item.type] }}</span>
                        <span class="tag" :class="item.status === 3 ? 'good' : 'warn'">{{ statusLabels[item.status] }}</span>
                      </div>
                      <strong>{{ item.name }}</strong>
                      <div class="inline">
                        <span class="tag" :class="item.isParticipant ? 'good' : ''">{{ item.isParticipant ? "事项参与者" : "仅关联地址" }}</span>
                        <span class="tag">{{ item.groupId ? `小组 #${item.groupId}` : "未入组" }}</span>
                        <span class="tag" :class="item.isRepresentative ? 'warn' : ''">{{ item.isRepresentative ? "已成为代表" : "非代表" }}</span>
                        <span class="tag" :class="item.hasVoted ? 'good' : ''">{{ item.hasVoted ? "已投票" : "未投票" }}</span>
                      </div>
                    </article>
                  </div>
                  <div v-else class="empty">该地址目前没有与任何事项形成关联关系。</div>
                </template>
              </div>
            </article>
          </section>

          <section v-else-if="dashboardSection === 'events'" class="dashboard-section-stack">
            <article class="card">
              <div class="section-heading">
                <div>
                  <h3>链上事件流</h3>
                  <p class="card-subtitle">把操作过程还原成可读的链上时间线。</p>
                </div>
                <div class="inline">
                  <button type="button" class="ghost" :class="{ 'is-active': eventFilter === 'all' }" @click="eventFilter = 'all'">全部</button>
                  <button type="button" class="ghost" :class="{ 'is-active': eventFilter === 'context' }" @click="eventFilter = 'context'">事项</button>
                  <button type="button" class="ghost" :class="{ 'is-active': eventFilter === 'representative' }" @click="eventFilter = 'representative'">代表</button>
                  <button type="button" class="ghost" :class="{ 'is-active': eventFilter === 'proposal' }" @click="eventFilter = 'proposal'">提案</button>
                </div>
              </div>
              <div v-if="filteredActivity.length" class="activity-list">
                <article v-for="item in filteredActivity.slice(0, 24)" :key="item.id" class="activity-item">
                  <div class="activity-dot" :class="item.tone"></div>
                  <div class="stack">
                    <div class="inline">
                      <strong>{{ item.title }}</strong>
                      <span class="tag">区块 #{{ item.blockNumber }}</span>
                      <span v-if="item.contextId" class="tag">事项 #{{ item.contextId }}</span>
                    </div>
                    <span class="muted">{{ item.detail }}</span>
                    <div class="inline muted">
                      <span>{{ formatDateTime(item.blockTime) }}</span>
                      <span class="mono">{{ shortAddress(item.txHash) }}</span>
                    </div>
                  </div>
                </article>
              </div>
              <div v-else class="empty">当前还没有链上事件记录。</div>
            </article>
          </section>

          <section v-else class="dashboard-section-stack">
            <article class="card">
              <div class="section-heading">
                <div>
                  <h3>政策历史</h3>
                  <p class="card-subtitle">政策文本以链上版本号为准，便于演示治理结果真正落地。</p>
                </div>
              </div>
              <div class="policy-history-grid">
                <div class="dashboard-structure-card">
                  <div class="inline">
                    <span class="tag good">当前版本 V{{ policyVersion }}</span>
                    <span class="tag">{{ governanceAddress ? shortAddress(governanceAddress) : "未设置治理地址" }}</span>
                  </div>
                  <p>{{ policyText || "暂无政策文本" }}</p>
                </div>
                <div v-if="dashboardData.policyHistory.length" class="policy-history-list">
                  <article
                    v-for="item in dashboardData.policyHistory"
                    :key="item.id"
                    class="policy-history-item"
                  >
                    <div class="inline">
                      <span class="tag">版本 {{ item.version }}</span>
                      <span class="tag">区块 #{{ item.blockNumber }}</span>
                      <span class="muted">{{ formatDateTime(item.blockTime) }}</span>
                    </div>
                    <div>{{ item.policyText }}</div>
                  </article>
                </div>
                <div v-else class="empty">当前还没有 PolicyUpdated 事件，说明政策仍停留在初始链上状态。</div>
              </div>
            </article>
          </section>
        </template>
      </div>
    </section>
  </section>
</template>
