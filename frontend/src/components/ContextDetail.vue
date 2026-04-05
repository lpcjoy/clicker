<script setup>
import { computed } from "vue";

const props = defineProps({
  context: {
    type: Object,
    default: null
  },
  detail: {
    type: Object,
    default: null
  },
  account: {
    type: String,
    default: ""
  }
});

const contextTypeLabels = ["代表选举", "提案表决"];
const statusLabels = ["组队中", "组内选举中", "提案投票中", "已完成"];

const groupedParticipantCount = computed(() => {
  if (!props.detail || !props.context) {
    return 0;
  }

  return props.detail.participants.filter((participant) =>
    props.detail.groups.some((group) => group.members.includes(participant))
  ).length;
});

const totalElectionVotes = computed(() => {
  if (!props.detail) {
    return 0;
  }

  return props.detail.groups.reduce((sum, group) => sum + group.memberCount, 0);
});

const finalizedGroupCount = computed(() => {
  if (!props.detail) {
    return 0;
  }

  return props.detail.groups.filter((group) => group.representativeFinalized).length;
});

function shortAddress(value) {
  if (!value) {
    return "-";
  }

  return `${value.slice(0, 6)}...${value.slice(-4)}`;
}
</script>

<template>
  <section class="card operations-detail-card">
    <h2>事项详情</h2>

    <div v-if="!context || !detail" class="empty">请选择一个事项查看参与范围、流程进度和链上结构。</div>

    <div v-else class="stack">
      <div class="operations-context-header">
        <div class="stack">
          <div class="inline">
            <span class="tag">#{{ context.id }}</span>
            <span class="tag">{{ contextTypeLabels[context.type] }}</span>
            <span class="tag">{{ statusLabels[context.status] }}</span>
            <span class="tag" :class="context.role.isParticipant ? 'good' : 'danger'">
              {{ context.role.isParticipant ? "当前账户具备事项身份" : "当前账户不具备事项身份" }}
            </span>
          </div>
          <h3>{{ context.name }}</h3>
          <p class="muted">{{ context.description }}</p>
        </div>
      </div>

      <div class="operations-summary-grid">
        <article class="participant-card stack">
          <h4>当前身份</h4>
          <div class="inline">
            <span class="tag" :class="context.role.isParticipant ? 'good' : 'danger'">
              {{ context.role.isParticipant ? "事项参与者" : "非事项参与者" }}
            </span>
            <span class="tag">{{ context.role.groupId ? `所在小组 #${context.role.groupId}` : "尚未入组" }}</span>
            <span class="tag" :class="context.role.isRepresentative ? 'warn' : ''">
              {{ context.role.isRepresentative ? "本事项代表" : "非本事项代表" }}
            </span>
          </div>
          <div class="mono">{{ account || "-" }}</div>
        </article>

        <article class="participant-card stack">
          <h4>事项边界</h4>
          <div class="inline">
            <span class="tag">{{ context.parentContextId ? `父事项 #${context.parentContextId}` : "根事项" }}</span>
            <span class="tag">参与者 {{ context.participantCount }}</span>
            <span class="tag">小组 {{ context.groupCount }}</span>
            <span class="tag">代表 {{ context.electedGroupCount }}</span>
            <span v-if="context.type === 0" class="tag">终止到 {{ context.finalRepresentativeTarget }} 位代表</span>
          </div>
          <div>
            <div class="label">事项创建者</div>
            <div class="mono">{{ context.creator }}</div>
          </div>
          <div v-if="context.type === 0" class="muted">
            当当前事项筛选后的代表人数小于等于 {{ context.finalRepresentativeTarget }} 时，这条链将不再允许继续创建“代表选举”子事项；此时可以停止，或者转入提案表决。
          </div>
        </article>
      </div>

      <div class="operations-stage-card stack">
        <h4>流程进度</h4>

        <template v-if="context.type === 0">
          <div class="operations-progress-grid">
            <div class="operation-progress-item">
              <span class="label">参与者已入组</span>
              <strong>{{ groupedParticipantCount }}/{{ context.participantCount }}</strong>
            </div>
            <div class="operation-progress-item">
              <span class="label">组内应完成投票</span>
              <strong>{{ totalElectionVotes }}</strong>
            </div>
            <div class="operation-progress-item">
              <span class="label">已确认代表小组</span>
              <strong>{{ finalizedGroupCount }}/{{ context.groupCount }}</strong>
            </div>
          </div>
        </template>

        <template v-else>
          <div class="operations-progress-grid">
            <div class="operation-progress-item">
              <span class="label">当前提案</span>
              <strong>{{ detail.proposal ? `#${detail.proposal.id}` : "暂无" }}</strong>
            </div>
            <div class="operation-progress-item">
              <span class="label">提案票数</span>
              <strong>{{ detail.proposal ? `${detail.proposal.yesVotes + detail.proposal.noVotes}/${context.participantCount}` : `0/${context.participantCount}` }}</strong>
            </div>
            <div class="operation-progress-item">
              <span class="label">执行状态</span>
              <strong>{{ detail.proposal?.executed ? "已执行" : "待执行" }}</strong>
            </div>
          </div>
        </template>
      </div>

      <article class="participant-card stack">
        <h4>事项参与者</h4>
        <div class="address-list">
          <span v-for="participant in detail.participants" :key="participant" class="address-pill mono">
            {{ participant }}
          </span>
        </div>
      </article>

      <template v-if="context.type === 0">
        <article class="participant-card stack">
          <h4>小组结构</h4>
          <div v-if="detail.groups.length" class="operations-group-grid">
            <div v-for="group in detail.groups" :key="group.id" class="group-card stack">
              <div class="inline">
                <span class="tag">小组 #{{ group.id }}</span>
                <span class="tag">{{ group.name }}</span>
                <span class="tag" :class="group.locked ? 'warn' : ''">
                  {{ group.locked ? "已锁定" : "未锁定" }}
                </span>
                <span class="tag">成员 {{ group.memberCount }}</span>
              </div>
              <div class="label">成员列表</div>
              <div class="address-list">
                <span v-for="member in group.members" :key="member" class="address-pill mono">
                  {{ member }}
                </span>
              </div>
              <div class="inline">
                <span class="tag" :class="group.representativeFinalized ? 'good' : 'warn'">
                  {{ group.representativeFinalized ? "代表已确认" : "代表待确认" }}
                </span>
                <span class="tag mono">
                  {{ group.representativeFinalized ? shortAddress(group.representative) : "尚未产生代表" }}
                </span>
              </div>
            </div>
          </div>
          <div v-else class="empty">当前事项还没有小组结构。</div>
        </article>

        <article class="participant-card stack">
          <h4>代表结果</h4>
          <div v-if="detail.representatives.length" class="address-list">
            <span v-for="representative in detail.representatives" :key="representative" class="address-pill mono">
              {{ representative }}
            </span>
          </div>
          <div v-else class="muted">当前尚未产生代表。</div>
        </article>
      </template>

      <template v-else>
        <article class="proposal-card stack">
          <h4>提案与投票结果</h4>
          <div v-if="detail.proposal" class="stack">
            <div class="inline">
              <span class="tag">提案 #{{ detail.proposal.id }}</span>
              <span class="tag" :class="detail.proposal.executed ? 'good' : 'warn'">
                {{ detail.proposal.executed ? "已执行" : "待执行" }}
              </span>
            </div>
            <strong>{{ detail.proposal.title }}</strong>
            <div class="muted">{{ detail.proposal.description }}</div>
            <div>
              <div class="label">拟更新政策文本</div>
              <div>{{ detail.proposal.proposedPolicyText }}</div>
            </div>
            <div class="inline">
              <span class="tag good">赞成 {{ detail.proposal.yesVotes }}</span>
              <span class="tag danger">反对 {{ detail.proposal.noVotes }}</span>
            </div>
          </div>
          <div v-else class="empty">当前事项还没有提案。</div>
        </article>
      </template>
    </div>
  </section>
</template>
