# 事项级身份治理平台（MVP）

一个面向本科毕业设计的最小可行智能合约治理平台，核心不是代币，而是**围绕具体事项动态确认谁有资格以什么身份参与决策**。

本项目重点实现三件事：

1. **成员资格**：你是不是这个系统的人。
2. **事项身份资格**：你是否有资格参与某个具体事项。
3. **分层治理闭环**：围绕当前事项自由组队、组内选代表、代表进入下一层继续选举或发起提案。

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
2. 创建根事项“班级班长选举（第一层）”；
3. 成员自由组队；
4. 锁定小组；
5. 组内一人一票选出代表；
6. 管理员使用上一层代表创建下一层事项；
7. 下一层可以继续“代表选举”，最终选出班长。

### 场景二：社区提案表决

1. 管理员导入社区家庭成员；
2. 创建根事项“社区家庭代表选举（第一层）”；
3. 每个家庭形成一个小组；
4. 每组选出家庭代表；
5. 管理员用这些代表创建“社区提案表决层”；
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
- 创建“社区家庭代表选举（第一层）”。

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

---

## 六、前端模块说明

前端为一个便于演示的 Vue 3 单页应用，按模块组织：

### 1. 钱包连接模块

- 连接 MetaMask；
- 显示当前账户和链 ID。

### 2. 成员状态展示模块

- 显示当前账户是否为全局成员；
- 显示管理员地址；
- 强调“成员资格”和“事项身份资格”不同。

### 3. 事项列表模块

- 列出所有事项；
- 显示事项类型、状态、父事项；
- 显示当前账户在该事项下是否有资格。

### 4. 事项详情模块

- 显示事项参与者；
- 显示当前账户在该事项中的组别与代表状态；
- 展示代表列表和父子事项关系。

### 5. 小组创建与加入模块

- 只有代表选举事项中的合格参与者可见；
- 在 `Grouping` 阶段使用；
- 创建小组时自动加入该组。

### 6. 小组成员展示模块

- 展示每个小组的成员；
- 展示是否已锁定；
- 展示是否已产生代表。

### 7. 组内代表投票模块

- 只允许本组成员对本组候选人投票；
- 一人一票；
- 候选人从本组成员中选择。

### 8. 下一层事项发起模块

- 仅在上一层选举事项完成后显示；
- 以上一层代表自动生成下一层参与者。

### 9. 提案创建模块

- 仅在提案事项中显示；
- 只有当前事项中的有资格者可发起。

### 10. 提案投票模块

- 一人一票，不按代币加权；
- 无资格成员不能投票。

### 11. 执行结果展示模块

- 读取 `GovernedBox.policyText` 和 `policyVersion`；
- 直观证明治理结果已落到链上状态。

---

## 七、关键合约接口速览

### `MemberRegistry`

- `addMember(address)`
- `addMembers(address[])`
- `isMember(address)`
- `getMembers()`

### `ContextGovernance`

- `createRootContext(...)`
- `createChildContextFromRepresentatives(...)`
- `createGroup(contextId, name)`
- `joinGroup(contextId, groupId)`
- `lockContextGroups(contextId)`
- `voteGroupRepresentative(contextId, candidate)`
- `finalizeGroupRepresentative(contextId, groupId)`
- `createProposal(contextId, title, description, proposedPolicyText)`
- `voteProposal(contextId, proposalId, support)`
- `executeProposal(contextId, proposalId)`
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

6. **默认只演示两层**
   - 第一层：基础成员自由组队并选代表；
   - 第二层：代表继续选举或提案表决。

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
4. 为什么 MVP 不引入治理代币，更能突出本项目的研究重点。
