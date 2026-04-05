<script setup>
const contextTypeLabels = ["代表选举", "提案表决"];
const statusLabels = ["组队中", "组内选举中", "提案投票中", "已完成"];

defineProps({
  contexts: {
    type: Array,
    default: () => []
  },
  selectedId: {
    type: Number,
    default: 0
  }
});

const emit = defineEmits(["select"]);

function formatParent(parentContextId) {
  return parentContextId === 0 ? "根事项" : `父事项 #${parentContextId}`;
}
</script>

<template>
  <section class="card">
    <h2>事项列表</h2>
    <p class="card-subtitle">每个事项都独立生成身份，互不自动继承。</p>

    <div v-if="!contexts.length" class="empty">暂无事项，请先由管理员创建或运行示例脚本。</div>

    <div v-else class="stack">
      <article
        v-for="item in contexts"
        :key="item.id"
        class="context-item"
        :class="{ active: selectedId === item.id }"
      >
        <div class="stack">
          <div class="inline">
            <span class="tag">#{{ item.id }}</span>
            <span class="tag">{{ contextTypeLabels[item.type] }}</span>
            <span class="tag" :class="item.role.isParticipant ? 'good' : 'danger'">
              {{ item.role.isParticipant ? "当前账户有资格" : "当前账户无资格" }}
            </span>
          </div>
          <strong>{{ item.name }}</strong>
          <span class="muted">{{ item.description }}</span>
          <div class="inline">
            <span class="tag">{{ statusLabels[item.status] }}</span>
            <span class="tag">{{ formatParent(item.parentContextId) }}</span>
            <span class="tag">参与者 {{ item.participantCount }}</span>
            <span class="tag">小组 {{ item.groupCount }}</span>
            <span v-if="item.type === 0" class="tag">终止到 {{ item.finalRepresentativeTarget }} 位代表</span>
          </div>
        </div>
        <button class="ghost" @click="emit('select', item.id)">查看详情</button>
      </article>
    </div>
  </section>
</template>
