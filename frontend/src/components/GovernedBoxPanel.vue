<script setup>
defineProps({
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
  }
});
</script>

<template>
  <section class="card">
    <h2>执行结果展示</h2>
    <p class="card-subtitle">这里显示提案执行后真正落链的业务状态。</p>
    <div class="stack">
      <div class="inline">
        <span class="tag good">政策版本：{{ policyVersion }}</span>
      </div>
      <div>
        <div class="label">当前政策文本</div>
        <div>{{ policyText || "暂无政策文本" }}</div>
      </div>
      <div>
        <div class="label">治理执行入口</div>
        <div class="mono">{{ governanceAddress || "-" }}</div>
      </div>
    </div>
  </section>
</template>

