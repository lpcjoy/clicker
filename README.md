# 事项级身份治理平台（MVP）

一个面向本科毕业设计的最小可行智能合约治理平台，核心不是代币，而是**围绕具体事项动态确认谁有资格以什么身份参与决策**。

本项目重点实现三件事：

1. **成员资格**：你是不是这个系统的人。
2. **事项身份资格**：你是否有资格参与某个具体事项。
3. **分层治理闭环**：围绕当前事项自由组队、组内选代表、代表进入下一层继续选举或发起提案。

当前前端额外提供一个**监控控制台**，把成员、事项层级、事件流、执行结果和政策历史直接按链上数据可视化出来，便于答辩展示“逻辑关系”和工作量。

---

## 一、整体架构说明

### 1. 架构目标

平台不使用 ERC20 治理代币，也不按持币数量计票。投票资格来自：

- 全局成员注册；
- 事项级参与者名单；
- 当前事项内形成的小组身份；
- 当前事项中产生的代表身份。

### 2. 合约职责划分

#### `contracts/MemberRegistry.sol`

负责全局成员准入：

- 管理员批量添加成员；
- 判断地址是否为系统成员；
- 提供最基础的“人”的注册能力。

#### `contracts/ContextGovernance.sol`

负责事项级治理流程：

- 创建事项；
- 为事项写入独立参与者集合；
- 自由组队与入组；
- 锁定小组，防止投票期变动；
- 组内代表选举；
- 生成事项级代表身份；
- 为代表选举事项配置“终止代表人数”；
- 用上一层代表创建下一层事项；
- 创建提案、投票、执行。

#### `contracts/GovernedBox.sol`

负责承接治理结果：

- 存储 `policyText`；
- 存储 `policyVersion`；
- 接收治理合约执行后的最终结果更新。

### 3. 身份模型

项目明确区分两类身份：

- **成员资格（global membership）**：由 `MemberRegistry` 维护；
- **事项身份资格（context identity）**：由 `ContextGovernance` 在每个 `contextId` 下单独维护。

这意味着：

- 同一地址在 `Context A` 有资格，不代表在 `Context B` 有资格；
- 同一地址在 `Context A` 是代表，不代表在 `Context B` 也是代表；
- 身份不会跨事项自动继承；
- 只有通过 `createChildContextFromRepresentatives` 才会把上一层代表显式带入下一层。

### 4. 事项状态流转

#### 代表选举事项

`Grouping -> Election -> Completed`

- `Grouping`：创建小组、加入小组；
- `Election`：小组成员为本组候选人投票；
- `Completed`：每组确认代表后结束。

#### 提案表决事项

`Proposal -> Completed`

- `Proposal`：有资格者创建提案并投票；
- `Completed`：提案执行后结束。

### 5. 层级终止规则

为了避免“代表可以无限往下继续选”的不合理情况，代表选举事项增加了链上终止规则：

- 每个代表选举事项在创建时都要设置 `finalRepresentativeTarget`；
- 当当前事项最终筛选出的代表人数小于等于这个值时；
- 系统不再允许继续创建“代表选举”类型的子事项；
- 但仍然允许停止在当前层，或者转入“提案表决”事项。

例如：

- 班长场景可以设置为 `1`，表示最终只保留 1 名总代表；
- 某些协商场景也可以设置为 `3`，表示最终保留 3 名代表后停止继续选举。

---

## 二、目录结构设计

```text
clicker/
├─ contracts/
│  ├─ ContextGovernance.sol
│  ├─ GovernedBox.sol
│  └─ MemberRegistry.sol
├─ scripts/
│  ├─ deploy.js
│  └─ seedDemoScenarios.js
├─ test/
│  └─ ContextGovernance.test.js
├─ frontend/
│  ├─ index.html
│  ├─ package.json
│  ├─ vite.config.js
│  └─ src/
│     ├─ App.vue
│     ├─ main.js
│     ├─ style.css
│     ├─ components/
│     │  ├─ AdminPanel.vue
│     │  ├─ ContextDetail.vue
│     │  ├─ ContextList.vue
│     │  ├─ DashboardPreview.vue
│     │  ├─ OperationRail.vue
│     │  ├─ GovernedBoxPanel.vue
│     │  ├─ MemberStatus.vue
│     │  └─ WalletPanel.vue
│     └─ contracts/
│        ├─ ContextGovernance.json
│        ├─ GovernedBox.json
│        ├─ MemberRegistry.json
│        └─ deployed.json
├─ hardhat.config.js
├─ package.json
└─ README.md
```

---

## 三、核心业务流程

### 场景一：班级选班长

1. 管理员导入全班成员地址；
2. 创建根事项“班级班长选举（第一层）”，并设置终止代表人数；
3. 成员自由组队；
4. 锁定小组；
5. 组内一人一票选出代表；
6. 管理员使用上一层代表创建下一层事项；
7. 下一层可以继续“代表选举”，直到代表人数收敛到阈值（如 `1`），或者转入提案事项。

### 场景二：社区提案表决

1. 管理员导入社区家庭成员；
2. 创建根事项“社区家庭代表选举（第一层）”，并设置终止代表人数；
3. 每个家庭形成一个小组；
4. 每组选出家庭代表；
5. 当代表人数收敛到预设阈值后，管理员用这些代表创建“社区提案表决层”；
6. 代表创建提案并投票；
7. 提案通过后更新 `GovernedBox.policyText`。

---

## 四、本地运行方式

### 1. 安装依赖

在项目根目录：

```bash
npm install
cd frontend
npm install
cd ..
```

### 2. 启动本地链

```bash
npm run node
```

### 3. 部署合约

新开一个终端：

```bash
npm run deploy:localhost
```

部署脚本会自动：

- 部署三个核心合约；
- 将 `GovernedBox` 的治理权限交给 `ContextGovernance`；
- 把 ABI 和部署地址导出到 `frontend/src/contracts/`。

### 4. 预置两个演示场景的根事项

```bash
npm run seed:localhost
```

该脚本会：

- 批量注册一批示例成员；
- 创建“班级班长选举（第一层）”；
- 创建“社区家庭代表选举（第一层）”；
- 默认将两个根事项的终止代表人数设为 `1`。

### 5. 启动前端

```bash
npm run frontend
```

浏览器打开 [http://localhost:5173](http://localhost:5173)。

### 6. MetaMask 使用说明

将 MetaMask 切换到本地 Hardhat 网络：

- RPC: `http://127.0.0.1:8545`
- Chain ID: `31337`
- Currency Symbol: `ETH`

你可以从 Hardhat 节点输出中导入多个测试账户，演示不同成员在不同事项下的身份变化。

---

## 五、测试说明

运行测试：

```bash
npm test
```

当前测试覆盖以下核心逻辑：

1. 成员注册；
2. 创建事项；
3. 创建小组；
4. 加入小组；
5. 同一事项下不能加入多个小组；
6. 锁组后不能改成员；
7. 组内代表投票；
8. 代表身份生成；
9. 由上一层代表创建下一层事项；
10. 创建提案；
11. 有资格成员投票；
12. 无资格成员不能投票；
13. 提案执行后更新 `GovernedBox`。
14. 达到终止代表人数后，不能继续创建“代表选举”子事项，但可以转入提案表决。

---

## 六、前端模块说明

前端为一个便于演示的 Vue 3 单页应用，目前分成两个主页面：

### 1. 监控控制台

- 采用“左侧侧边栏 + 右侧工作区”的布局；
- 所有数据直接来自链上状态和事件；
- 用于展示事项逻辑关系、事件时间线和执行结果。

监控控制台包含以下核心区域：

- `总览`：成员数、事项数、最新区块、政策版本、执行证明；
- `事项关系`：按根事项拆成多棵树，展示父子事项层级；
- `过程追踪`：围绕当前事项展示组队、投票、确认代表、提案执行等过程；
- `地址追踪`：输入一个地址，查看它在不同事项中的身份变化；
- `事件流`：读取链上事件日志形成时间线；
- `政策历史`：展示 `GovernedBox` 的版本变化。

### 2. 业务操作页

- 采用“左侧事项列表 + 中间事项详情 + 右侧当前事项操作”的三栏布局；
- 让事项再多时也不会把整页无限拉长；
- 右侧操作栏会明确提示当前操作的是哪个事项。

### 3. 管理员模块

- 管理员可批量导入成员；
- 管理员可创建根事项；
- 创建代表选举事项时需要设置 `终止代表人数`。

### 4. 事项列表与详情

- 列出所有事项；
- 显示事项类型、状态、父事项、参与者数量和终止代表人数；
- 显示当前账户在该事项中的身份、组别与代表状态；
- 展示参与者、小组结构、代表结果或提案信息。

### 5. 当前事项操作区

- 只显示当前选中事项可执行的链上动作；
- 默认折叠流程提醒，只显示“当前最该做的一步”；
- 达到终止阈值后，会阻止继续发起“代表选举”子事项，并提示可停止或转入提案表决。

---

## 七、关键合约接口速览

### `MemberRegistry`

- `addMember(address)`
- `addMembers(address[])`
- `isMember(address)`
- `getMembers()`

### `ContextGovernance`

- `createRootContext(name, description, contextType, finalRepresentativeTarget, participants)`
- `createChildContextFromRepresentatives(...)`
- `createGroup(contextId, name)`
- `joinGroup(contextId, groupId)`
- `lockContextGroups(contextId)`
- `voteGroupRepresentative(contextId, candidate)`
- `finalizeGroupRepresentative(contextId, groupId)`
- `createProposal(contextId, title, description, proposedPolicyText)`
- `voteProposal(contextId, proposalId, support)`
- `executeProposal(contextId, proposalId)`
- `getContext(contextId)`：返回事项元数据，包含 `finalRepresentativeTarget`
- `getAccountContextState(contextId, account)`

### `GovernedBox`

- `policyText()`
- `policyVersion()`
- `setGovernance(address)`
- `updatePolicy(string)`

---

## 八、MVP 边界与当前简化假设

为了保证本科毕业设计能按期完成，本项目主动做了以下简化：

1. **不引入治理代币**
   - 不使用 ERC20；
   - 不使用 ERC20Votes；
   - 不使用 Governor。

2. **不引入复杂身份认证**
   - 默认管理员导入的地址即可信成员；
   - 不做 DID / KYC / 生物识别。

3. **不引入复杂经济机制**
   - 不做质押；
   - 不做收益分配；
   - 不做惩罚与激励。

4. **不引入复杂时序**
   - 当前投票没有链上时间窗口；
   - 为了演示方便，管理员或事项创建者可在必要时推进阶段。

5. **提案事项只保留一个核心提案**
   - 每个提案事项仅允许一个主提案；
   - 更方便答辩和演示闭环。

6. **层级数量不写死，但用终止规则限制继续派生**
   - 可以继续创建多层事项；
   - 但每条代表选举链会在达到 `finalRepresentativeTarget` 后停止继续选举；
   - 从而避免无限递归式地继续向下创建选举事项。

---

## 九、未来可扩展方向

1. **增加时间窗口**
   - 给组队、投票、执行增加时间限制；
   - 减少管理员手动推进阶段的依赖。

2. **引入候选人登记机制**
   - 先报名，再投票；
   - 使选举流程更规范。

3. **引入事项模板**
   - 班级选举模板；
   - 社区提案模板；
   - 企业内部协商模板。

4. **引入多提案并行**
   - 一个事项下允许多个提案；
   - 每个提案拥有独立投票记录。

5. **引入 Timelock**
   - 在复杂度可控时，为提案执行增加延迟期。

6. **引入链下辅助展示**
   - 使用 The Graph 或后端缓存提升查询体验；
   - 但不改变链上身份逻辑本身。

---

## 十、答辩时建议强调的设计点

你可以用下面这句话概括整个项目：

> 治理的核心不是代币，而是围绕具体事项确认谁有资格以什么身份参与决策。

建议答辩时重点强调：

1. 为什么成员资格和事项身份资格必须分开；
2. 为什么同一地址在不同事项中的身份必须彼此隔离；
3. 为什么用“围绕事项临时生成身份”比“长期固定权力”更贴近现实治理；
4. 为什么前端监控控制台要坚持直接展示链上数据，而不是手工写死演示内容；
5. 为什么用“终止代表人数”比“固定只选两层”更贴近真实治理场景；
6. 为什么 MVP 不引入治理代币，更能突出本项目的研究重点。
