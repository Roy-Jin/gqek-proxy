# 后台管理员模式设计与接口参考

> 数据来源：后台前端打包代码（gqpc.jxmediacenter.com）逆向分析 + 现有 Flutter 工程调研。
> 本文档作为实现后台管理员模式的接口与交互基准。

## 1. 需求与已确认决策

- 登录页支持后台账号：用户名以 `@` 开头时请求后台系统，例如输入 `@admin` 实际用 `admin` 登录。
- 后台 baseUrl：`https://gqpc.jxmediacenter.com/prod-api`；普通账号 baseUrl 保持原值。
- 后台加密/签名协议与现有 App 完全一致（相同密钥与拦截器）。
- 后台接口：
  - 登录：`POST /login`，body `{username, password, code, uuid, schoolId}`（**必须带 schoolId**，后台登录页同样必选学校）。
  - 验证码：`GET /captchaImage`，返回 `{captchaEnabled, uuid, img}`（img 可能带 data:image 前缀）。
  - 学校列表：`GET /system/school/listForLogin`。
  - 用户信息：`GET /getInfo` → `{data:{user, roles, permissions, isDefaultPassword}}`。
  - 退出：`POST /logout`。
- 输入 `@` 时自动切换到后台：验证码与学校列表改为从后台 baseUrl 获取；提交时去掉开头的 `@`；登录后跳过普通账号的 `fetchScope` / 团队成员校验。
- 后台账号独立保存：已保存账号按 `backend + userId` 隔离（避免与普通账号 userId 冲突），界面显示「后台」标识，可与普通账号互相切换。
- 后台首页底部 4 个 Tab（固定显示，不做前端权限隐藏）：
  1. 活动：素质拓展活动管理 + 志愿公益活动管理（页内切换）
  2. 待办：工作事务审批管理（audite/auditing）
  3. 管理：学生管理，后续可扩展其他板块
  4. 关于：沿用原关于页（账号、设置、退出等）
- 首期功能要完整：活动管理/志愿公益管理（列表、详情各 Tab、审核、完结报告、取消/删除/推荐、报名与成绩管理等）、审批管理（列表、筛选、详情、审核、轨迹、导出）、学生管理（列表筛选、新增/编辑、删除、重置密码、导入导出）、活动创建/编辑（志愿 + 素质拓展，参考 H5 与后台接口）。

## 2. 认证 / 网络 / 会话改造

### 2.1 后端标识与 baseUrl
- 新增 `ApiBackend { app, admin }`（建议 `lib/core/network/api_backend.dart` 或 `app_config.dart`）。
- `AppConfig` 新增 `adminApiBaseUrl` 与 `baseUrlFor(ApiBackend)`。
- `ApiClient`：
  - 增加 `String Function()? baseUrlResolver`，在 Dio 拦截器中将 `RequestOptions.baseUrl` 设为 `extra['gqek.baseUrl'] ?? resolver() ?? 默认值`（必须在 `CryptoInterceptor` 之前，保持 `options.path` 为相对路径，签名逻辑不变）。
  - 各请求方法增加可选 `String? baseUrl`，写入 `Options.extra`；现有调用点零改动。
- `apiClientProvider` 传入基于 `sessionProvider.backend` 的 resolver，使登录后所有现有 API 自动走当前后端。
- 登录前调用：`AuthApi` 方法增加可选 `baseUrl`；新增后台登录方法（路径 `/login`，带 schoolId）。`getCaptchaImage`、`getSchoolsForLogin`、`getInfo`、`logout` 支持 baseUrl。
- `OssService.resolveUrls` 增加可选 baseUrl（已保存账号头像解析按账号 backend 选 baseUrl）；OSS URL 缓存若跨后端冲突，可加 backend 维度。

### 2.2 会话与多账号
- `SessionState` 增加 `backend`（默认 `app`）与 `permissions`（`List<String>`）；`fromJson/toJson/copyWith` 同步（旧数据缺省 app）。
- `SavedAccount` / `AccountSummary` 增加 `backend`；主键改为 `backend:userId`；`AccountsController.remember/forget/findByUserId` 同步；页面缓存 key（`AppStorage` 缓存前缀、控制器缓存 key、`ValueKey`）按复合账号键隔离。
- `SessionController`：
  - `loginWithUser` 增加 `backend`、`permissions` 参数。
  - `switchAccount` / `checkAuth`：后台账号只用对应 baseUrl 调 `getInfo`，跳过 `fetchScope` 与 `hasMembership` 校验；普通账号保持原逻辑。
  - `logout` / `refreshCurrentUser` 按当前 backend 走（resolver 自动处理，需确保切换时 session 先更新）。
- `RootGate`：`session.backend == admin` 时渲染 `AdminRootShell(key: ValueKey('admin:${userId}'))`。
- `LoginPage`：
  - 用户名输入改普通文本键盘；监听用户名，`trim().startsWith('@')` 判定后台模式，模式切换时重新拉取对应后端的验证码与学校列表。
  - 提交时后台模式去掉 `@`，调用 `/login`；成功后 `getInfo` → 跳过 `fetchScope` → `loginWithUser(backend: admin, permissions: ...)`。
  - 已保存账号按钮/弹层/关于页账号列表显示「后台」标识；切换账号按账号 backend 走。
  - 管理员密钥登录：暂不支持（或明确提示仅账号登录），避免普通 fetchScope 校验拒绝。

### 2.3 后台首页 Shell
- 新建 `lib/app/shell/admin_root_shell.dart`：复制 RootShell 结构，4 个 Tab：
  - scroll keys: `admin-activity`、`admin-todo`、`admin-manage`、`admin-about`
  - 页面：AdminActivityPage、AdminTodoPage、AdminManagePage、AboutPage
  - 保留 `PageActivityScope`、`ToastService.floatingBar`、`BottomInsetScope`。
  - 管理员不读取 `defaultEntry`，固定从活动 Tab 开始。
- prism_ui 的 NavigationDock/NavigationBar 已支持 4 个目的地，无需修改。

## 3. 后台接口参考（前缀均为后台 baseUrl）

### 3.1 活动状态枚举（activity_status）
0 草稿 draft；1 待审核 wait check；2 待报名 wait register；3 正在报名 registering；4 等待开始 wait start；5 正在进行 starting；6 等待完结 wait end；7 完结审核中 end check；8 完结被驳回 end reject；9 完结被拒绝 end refuse；10 已完结 end；98 已取消 cancel；99 被驳回 reject。

### 3.2 通用/字典
- 字典：`GET /system/dict/data/type/{dictType}`，返回 `data[]`（dictLabel/dictValue/listClass/cssClass）。
- 活动分类：`GET /system/classify/list/all` params `{schoolId}`（`opeType:"60"` 可选）→ `data[{classifyId,classifyName,parentId,covertHour}]`。
- 院系列表：`GET /teach/college/queryCollegeNameList?schoolId=` → data[{collegeId,collegeName}]；`GET /teach/college/list {schoolId}` → rows。
- 专业：`GET /teach/major/queryMajorNameList?collegeId=` → data[{majorId,majorName}]。
- 班级：`GET /teach/class/queryClassNameList?majorId=` → data[{classId,className}]；远程搜索 `GET /teach/class/queryClassList {schoolId, className, classId}` → rows[{classId,className}]。
- 学校：`GET /system/school/queryBySchoolName` → data[{schoolId,schoolName}]；`GET /system/school/listForLogin`。
- 部门/组织：`GET /system/dept/list {schoolId}` / `{schoolId, orgType:2}` → data[{deptId,deptName,orgType}]。
- 活动流程：`GET /system/definition/list {schoolId, proType:"0"|"3"|"7", opeType:"60", status:"0"}` → rows[{processId,processName,processDesc}]。
- 用户搜索：`GET /system/user/getPageUserList {userName, schoolId, userType?, pageNum:1, pageSize:20}` → data.rows[{userId,userName}]。
- 用户详情：`GET /system/user/student/{userId}` → data.user（含 nickName/phonenumber 等）；教师同端点也用于取昵称。
- 团队列表（志愿创建）：`GET /system/team/schoolAlllist {pageNum:1,pageSize:9999}` → rows[{teamId,teamName}]。
- 管理员判定：`GET /system/school/isSchoolAdministrator {userId}` → data bool。
- OSS：`POST /system/oss/upload`（multipart），`GET /system/oss/listByIds/{ossIds}`，`GET /system/oss/download/{ossId}`（需直接带 Bearer token，可用现有 OssService/上传逻辑）。

### 3.3 素质拓展活动管理

#### 列表
- 入口页签：`活动列表`（默认 tableList）；`schoolId != "103"` 显示 `省级活动`（schoolTypeList:0）；`schoolId == "103"` 显示 `其他活动`（schoolTypeList:0）。首期可实现主活动列表；省级/其他可复用同列表 + 参数。
- 列表：`GET /activity/activityInfo/list`，默认参数：
  `{pageNum:1,pageSize:10,activityName:"",maintainerId:null,activityInfoUndertakeLists:[],status:"",studentId:"",activityClassifyId:null,dateRange:null,schoolTypeList:1,scoreFlag:"",processId,historyFlag}`
  查询前：dateRange 两项 → `activityStartTime`、`activityEndTime`；`undertakeId = activityInfoUndertakeLists.length ? activityInfoUndertakeLists : null`。返回 `{rows,total}`。
- 草稿列表：`GET /activity/activityInfo/myActivitiyInfoByDraft`。
- 筛选控件：活动分类、主办单位、活动名称、状态、管理员（远程搜索写 studentId）、学时确认 scoreFlag、活动类型 historyFlag、所属流程 processId、承办单位、活动时间。
- 行字段：activityId/activityName/maintainerName/provinceFlag/studentName/studentPhone/activityClassifyName/attendTime/activityStartTime/activityEndTime/status/scoreFlag/createBy/studentId/maintainerFlag/schoolAdministrator/historyFlag/suggestFlag。
- 行操作：
  - 查看：跳详情。
  - 编辑：`status ∉ {10,99,98}` 且 `createBy==userId || schoolAdministrator` 且 `historyFlag!=1`；跳转编辑。
  - 历史活动编辑：`historyFlag==1`；走 `already` 编辑接口（可后续支持）。
  - 删除：`status ∈ {99,98}` 且 `createBy==userId || maintainerFlag || schoolAdministrator` → `DELETE /activity/activityInfo/{activityId}`。
  - 取消：`status ∈ 1..10` 且同上身份 → 弹窗原因必填 ≤300 → `GET /activity/activityInfo/activityCancellation {activityId, reason}`。
  - 复制：`createBy==userId || studentId==userId || schoolAdministrator` → 复制到创建表单（清除 activityId/qrId 等）。
  - 推荐/取消推荐：`status ∈ {2,3,4,5}` → `GET /activity/activityInfo/suggest/{activityId}`（`suggestFlag=="0"` 为推荐，否则取消推荐）。
  - 导出：`POST /activity/activityInfo/export`（表单参数，isEncrypt 明文）→ 下载文件；导入：`POST /activity/activityInfo/import`（multipart：file/processId/message），`importMenber`（file/schoolId/processId/message）。
- 草稿操作：列表草稿弹层、删除（同 DELETE）、继续编辑。

#### 详情
- `GET /activity/activityInfo/{activityId}`（params `{activityId}`）→ data。
- 详情后处理：`activitiyLimitInfoVo.limitGrade` 字符串按逗号拆数组。
- 头部展示：createByName/createTime/activityAvatar/activityName/学时/activityLocation/主办单位/报名时间/status/studentName(活动管理员)/processName/活动时间/studentPhone。
- 头部操作：
  - 审核：当由审核入口进入（auditId 参数）时显示；弹窗 `auditStatus` 通过 "1" / 不通过 "2"，`auditOption`（不通过必填）；提交 `POST /audit/auditInfo/audit` body `{ids:[auditId], auditStatus:"1"|"2", auditOption}`。
  - 提交完结报告：`status==6` 且 `createBy==userId || studentId==userId || schoolAdministrator`；字段 `fund`（必填，`/^[0-9]{1,10}(\.[0-9]{1,2})?$/`）、`reportContent`（必填 ≤300）、`reportAttchment`（附件必填）→ `POST /activity/activityInfo/finish` body `{activityId, fund, reportContent, reportAttchment}`。
- Tab 条件（!historyFlag 额外限定）：
  - 基本信息：始终
  - 报名列表：status ∈ 3..10
  - 成绩管理：status ∈ {6,7,8,9,10} 且 !historyFlag
  - 完结报告：status ∈ {7,8,9,10} 且 !historyFlag
  - 活动评价：status == 10 且 !historyFlag
  - 已删除成员：3 ≤ status ≤ 10 且 !historyFlag

#### 基本信息 Tab
- 取详情字段展示：承办单位（provinceFlag=="1"→省团委，否则 activitiyInfoUndertakeLists[].undertakeName）、限制人数/参与人数、参与学校/院系/组织/分类/年级、报名是否审核（signUpAudit=="0" 否）、签到位置固定/范围/方式、指导老师（teacherName/instructTime/instructLabel）、taskFlag、limitSex、activityType、checkinFlag、limitIntegrity、activityMsg、qrId、activityAttach。
- 审核轨迹：`GET /activity/activityInfo/getProcessByActivityId {activityId, type}`：
  - 普通：type 0（活动创建审核）、type 8（活动完结审核，有数据才显示）。
  - historyFlag==1：先取详情 `toExamineId`，再 `{activityId: toExamineId, type: 19}`。
  - 返回 `data.businessAuditTrajectoryList[]`：`{auditResult, auditOption, auditTime, auditUserNameList:[]}`；auditResult 对应 node_status 字典。

#### 报名列表 Tab
- 顶部个人报名(1)/团队报名(2)。
- 个人：
  - 列表 `GET /activity/member/getApplicationList` params `{pageNum,pageSize,status,studentName,activityId}` → rows/total。
  - 状态字典 `activity_sign_status`（筛选排除 value=1）。
  - 行字段：studentName（studentIdentity==1 加(管理员)，==2 加(协管员)）、studentNo、collegeName、status、dataSource、schoolScore(historyFlag==1)、studentId、memberId、studentIdentity。
  - 导出：`POST /activity/member/export`（form+加密）。
  - 批量删除：`DELETE /activity/member/delete/{memberIds逗号拼接}/{activityId}`（源码如此，联调确认）。
  - 行删除（status<10 且非管理员身份）：弹窗 `amount` 扣诚信值可选 → `DELETE /activity/member/{studentId}/{activityId}` params `{amount}`。
  - 补录人员：用户搜索 `getPageUserList {userName, schoolId, userType:"1", pageNum:1,pageSize:20}`；提交 `GET /activity/member` params `{activityId, userId, addScore}`（源码为 GET，联调确认）；批量导入 `POST /activity/member/import?updateSupport=0&activityId={id}`（multipart file）。
  - 历史已完结（historyFlag==1 && status==10）：全部删除 `DELETE /activity/member/deleteAllMemberAndDeductCredits {activityId}`；删除选中 `DELETE /activity/member/deleteMemberAndDeductCredits {activityId, memberIds[]}`；修改学时 `PUT /activity/member/updateMemberCredits {activityId, userId, schoolScore}`。
- 团队：
  - 列表 `GET /activity/member/getTeamApplicationList` params `{pageNum,pageSize,status,studentName,activityId}` → rows/total；行字段 teamId/teamName/teamCreationName/teamUserNo/teamNum/status/teamAvatar。
  - 查看成员 `GET /system/teamMember/listByActivityId {teamId, activityId}` → data[]（memberUserName 姓名、memberName 学号、phone、memberFlag==1 队长、studentId/memberUserId）。
  - 导出 `POST /system/teamMember/export`。
  - 删除团队 `DELETE /activity/member/deleteApplicationByTeamId/{activityId}/{teamId}`。
  - 删除团队成员 `DELETE /activity/member/deleteApplicationByStudentId` body `{teamId, studentIds[], activityId}`。

#### 成绩管理 Tab
- 列表 `GET /activity/member/performanceList` params `{signFlag, studentIdentity, schoolId, jobFlag, userName, pageSize:10, pageNum:1, activityId}` → rows/total。
- 统计 `GET /activitiy/sign/signInfo/{activityId}` → data.fullTimeSum/absenceSum。
- 筛选字典：checkin_record_type、activity_member_identity、task_flag。
- 行字段：memberId/studentId/studentName/userName/studentIdentity/attendTime/signInfos/taskInfoVos/dataSource/schoolScore/provinceScore。
- 考勤详情 `GET /activitiy/sign/list {studentId, activityId}` → rows[{signTime,signMode,signType,signFlag}]；作业详情 `GET /activity/taskInfo/list {studentId, activityId}` → rows[0].taskContent/taskAttchment。
- 操作：
  - 学时确认：`status==10 && rows.length>0 && !scoreFlag=="1" && 管理视角` → `POST /activity/activityInfo/creditHourConfirmation` params `{activityId}`。
  - 学时转换（省级）：`POST /activity/activityInfo/shiftOfHours` body `{activityId, activityClassifyId, normalScore, coordinatorScore, administratorScore, type:"2"}`。
  - 批量改分：`POST /activity/member/updateClassHour` body `{activityId, studentIds[], score}`。
  - 行改分先 `GET /activity/member/{memberId}` 取初值。
  - 批量删除/删行已确认学时：`DELETE /activity/member/deleteMemberAndDeductCredits` body `{activityId, memberIds[]}`；未确认学时删行 `DELETE /activity/member/{studentId}/{activityId}`。
  - 导出 `POST /activity/member/exportperformanceList`。
- 管理视角：`source=="manage" || isAudit==1`；学时已确认 `scoreFlag=="1"`；`schoolAdministrator` 判定。

#### 完结报告 / 活动评价 / 已删除成员
- 完结报告：`GET /activity/finishReport/queryByActivityId?activityId=` → data{reportContent,fund,createTime,reportAttchment}。
- 活动评价：`GET /activity/evaluate/list?activityId=` → rows[{evaluateId,createByNickName,createByName,evaluateContent,createTime,score}]；`GET /activity/evaluate/score/{activityId}` → data.score。
- 已删除成员：`GET /activity/member/listDeleted` params `{pageNum,pageSize,status,studentName,activityId}` → rows/total；行字段 studentName/name/deleteTime/studentId；恢复 `GET /activity/member/recover` params `{activityId, studentId}`（仅 status<10 且管理身份）。

### 3.4 志愿公益

#### 列表
- `GET /activity/volunteer/list`，参数同活动列表但默认 `schoolTypeList:1`，`activityInfoUndertakeLists` 为空时 `undertakeId:null`；返回 rows/total。
- 筛选：activityName、status（activity_status）；后台另有主办单位/分类/时间等可保留扩展。
- 列：activityName、主办单位（provinceFlag=="1" 省团委）、leaderName（队长）、studentPhone、activityClassifyName、serviceTime（时长）、status。
- 行操作（本人判定 `createBy==userId || row.schoolAdministrator`）：
  - 查看 → 志愿详情。
  - 编辑：`status ∉ {10,99,98}` 且有权限 → 志愿创建表单 update。
  - 取消：`status ∉ {10,98}` 且有权限 → 原因必填 → `GET /activity/volunteer/activityCancellation` params `{reason, activityId}`。
  - 复制：有权限 → 复制到志愿创建表单。
  - 删除：`status==98||status==99` 且有权限 → `DELETE /activity/volunteer/{activityId}`。
  - 发布/新建：`POST /activity/volunteer`（表单页）。
- 志愿活动审核 tab：仅 `schoolId=="103"` 显示；实际调用 `GET /activity/activityInfo/list`（params 同活动列表），操作同活动列表（查看 → 活动详情；编辑/复制 → 素质拓展表单；删除/取消/推荐同 3.3）。注意压缩代码中列绑定错位，实现时按合理字段展示。

#### 详情
- `GET /activity/volunteer/{activityId}` → data；limitGrade 拆数组。
- 头部：createByName/createTime/activityAvatar/activityName/activityLocation/maintainerName/报名时间/status/studentName(活动管理员)/processName/活动时间/studentPhone。
- 审核：若带 auditId，弹窗同活动，`POST /audit/auditInfo/audit`。
- Tab：基本信息（始终）、报名列表（3,4,5,6,8,9,10；无 member 审核但可展示）、完结报告（7,8,9,10）、活动评价（10）、成绩管理（10，可复用）。
- 基本信息：limitPeople、signUpAudit("0" 否)、checkinType=="1" 显示位置固定/范围、指导老师、taskFlag、checkinFlag、checkinType（checkinFlag!="0" 时）、activityMsg、qrId、activityAttach。
- 报名列表（团队制）：`GET /activity/member/getTeamApplicationList` params `{pageNum,pageSize,status,studentName,activityId}`；筛选用全部 `activity_sign_status`；列 teamId/teamName/teamCreationName/teamUserNo/teamNum/status；导出 `POST /activity/member/export`；查看成员 `GET /system/teamMember/listByActivityId {teamId, activityId}`。
- 完结报告、评价同活动（3.3）。
- 成绩管理同活动（3.3）。

#### 志愿活动创建/编辑
- 外层步骤：选择流程（`GET /system/definition/list {schoolId, proType:"3", status:"0"}`）→ 填写信息 → 提交成功。带 activityId 时直接进入填写（update/copy 共用 GET `/activity/volunteer/{id}`）。
- 表单字段（formData）：
  - activityName 必填
  - maintainerId 必填（update 且 status∉{0,1} 禁用）；选项 `/system/team/schoolAlllist {pageSize:9999,pageNum:1}` 的 teamId/teamName
  - activityClassifyId 必填；选项 classify/list/all `{schoolId}`
  - studentPhone 必填，正则 `/^1[3-9]\d{9}$/`
  - limitPeople 必填，正整数
  - registerStartTime/EndTime 必填（datetime，今天之前不可选）
  - activityStartTime/EndTime 必填
  - serviceTime 必填（number，≥0，≤99999999；update 且 status∉{0,1} 禁用）
  - activityLocation 必填
  - activityMsg textarea ≤300
  - activityAvatar 活动海报必填（1 张，ossId 字符串/上传）
  - activityAttach 附件可选
  - 指导教师列表 activitiyTeacherBoList：teacherId（远程搜索 getPageUserList `{userName,userType:"0",schoolId}` → userId，选中后 GET `/system/user/student/{id}` 取 nickName）、instructTime（输入）；最多 5 行；提交时仅保留两项都有值的行
  - signUpAudit 单选框（默认 "0"，update 且 status∉{0,1} 禁用）
  - checkinFlag 单选框（默认 "0"；禁用条件同上）；checkinType 仅 checkinFlag!="0" 显示；checkinFlag!="0" && checkinType==1 显示打卡地点（signAdd、signRadius、signLatitude、signLongitude；地图选点）
- 校验与提交：
  - 时间顺序：registerStart < registerEnd < activityStart < activityEnd；新建时报名开始 ≥ 当前时间。
  - 提交赋值：`schoolId`、`activityType:"2"`、`provinceFlag:"0"`、`signUpType:"2"`、`activitiyLimitInfoBo:{limitPeople, signUpAudit}`。
  - update：`PUT /activity/volunteer` body formData。
  - create：`POST /activity/volunteer` body formData + processId。
  - copy：删除 activityId/qrId 后 `POST /activity/volunteer`。
- 编辑锁定（update）：status∉{0,1} 禁用 serviceTime/signUpAudit/checkinFlag/checkinType/maintainerId；status∉{0,1,2} 按阶段 3/4/5/其他 禁用相应时间字段。
- 编辑/复制加载：详情对象直接铺到 formData；`activitiyLimitInfoVo.limitPeople/signUpAudit` 回填；`activitiyTeacherVoList` 回填教师行。

### 3.5 素质拓展活动创建/编辑（activity/template）

- 步骤：选择流程 → 填写信息（基本信息 / 学时配置 / 报名信息 / 考核方式 四个分区）。
- 流程：`GET /system/definition/list {schoolId, opeType:"60", proType:"0", status:"0"}` → rows（必选 processId）。
- 初始化空表单（create）：
  `activityType:"0", provinceFlag:"0", taskFlag:"0", checkinFlag:"0", checkinType:"0", activityTeacherList:[{activityId:null,teacherId:null,teacherName:"",instructTime:"",instructLabel:""}], activitiyTeacherBoList:[], activitiyInfoUndertakeLists:[], activityLimitInfoBo:null, activitiyClassHourList:null`
- 基本信息：
  - activityName 必填 1~50
  - activityClassifyId 必填（分类 `{schoolId}`）；onChange 取 covertHour 显示「1学分=X学时」
  - maintainerId 必填（`/system/dept/list {schoolId}` → deptId/deptName/orgType）
  - registerStartTime/registerEndTime/activityStartTime/activityEndTime（datetime，今天前不可选）
  - activityDegree 必填（字典 activity_degree，value=="0" 禁用）
  - undertakeId 多选必填（dept/list，最多 5）
  - studentId 管理员必填（远程搜索 getPageUserList `{userName,schoolId,pageNum:1,pageSize:20}` → userId，选中后 GET `/system/user/student/{id}` 回填 studentPhone/studentName）
  - studentPhone 必填（11 位）
  - fund 可选（`/^[0-9]{1,10}(\.[0-9]{1,2})?$/`）
  - activityAvatar 必填（1 张）；activityAttach 可选
  - activityLocation 必填 1~50
  - activityMsg 必填 ≤300
  - 指导教师列表 activityTeacherList（最多 5 行）：teacherId（远程搜索 userType:"0"，选后取昵称）、instructTime（数字必填，`/^[0-9]{1,8}(\.[0-9]{1,2})?$/`）、instructLabel 可选
- 学时配置：commonTime（普通成员，studentIdentity "0"）、assistTime（协管员 "2"）、manageTime（管理员 "1"），必填数字，映射 `activitiyClassHourList`。
- 报名信息（activitiyLimitInfoBo）：
  - signUpType（字典 sign_up_type）、signUpAudit（字典 sign_up_audit）
  - limitOrganizationEnum（limit_organization，=="1" 显示 limitOrganization 多选 ≤5，来源 dept/list orgType:2）
  - limitDepartmentEnum（limit_department，=="1" 显示 limitDepartment 多选 ≤5，来源 college/list {schoolId}）
  - limitGradeEnum（limit_grade，=="1" 显示 limitGrade 多选 ≤5，来源字典 grade_type）
  - limitSchoolEnum（省级 limit_school，=="1" 显示 limitSchool 多选，来源 school/queryBySchoolName）
  - limitSex（字典 limit_sex）
  - limitPeople 必填
  - limitIntegrity 可选（`/^[0-9]{1,5}(\.[0-9]{1,2})?$/`）
- 考核方式：taskFlag（字典 task_flag）、checkinFlag（字典 checkin_flag）、checkinFlag!="0" 时 checkinType（字典 checkin_type）；checkinFlag!="0" && checkinType==1 时打卡地点（signAdd/signRadius/signLatitude/signLongitude）。
- 提交：
  - update（或更新草稿）：`PUT /activity/activityInfo` body formData；数组字段 join(",")（undertakeId/limitOrganization/limitSchool/limitDepartment/limitGrade）；`source=0`；写入 activitiyLimitInfoBo、activitiyTeacherBoList、activitiyClassHourList 的 attendTime。
  - create/copy/暂存：`POST /activity/activityInfo` body formData；create 带 processId；copy 清 status/activityId 等；课时配置重建 3 条；checkinFlag=="0" 清空打卡地点。
  - 暂存：status="0"；草稿更新：status="0" 走 PUT。
- 编辑/复制加载：详情 `GET /activity/activityInfo/{id}` → data；copy 时清 activityId/signFlag/signOutFlag/suggestFlag/status；数组字段按逗号拆分回填；学时 3 条回填 common/assist/manage；教师回填。

### 3.6 审批管理（待办 Tab）

- 列表：`GET /audit/auditInfo/list`，参数：
  `{pageNum:1,pageSize:10,businessName,initiatorUserName,businessTypeCode,operationTypeCode,auditResult,initiatorBeginTime,initiatorEndTime,platform:"0",value:""}`。
- 列表返回字段：id、auditId、businessName、businessDesc、initiatorUserName、auditOption、businessTypeName、operationTypeName、auditResult、auditTime、createTime、link、operationType、businessId。
- 业务类型树：`GET /audit/auditInfo/getBusinessTypeTree` → data[]（节点 `{id, businessName, childrenList[]}`）；业务类型下拉取顶层 `id/businessName`，操作类型下拉取所选节点 childrenList 的 `id/businessName`。
- 审核结果筛选：字典 `node_status`（推断 0/1/2/3 对应 wait/process/success/error；运行时从字典接口获取）。
- 审核提交：`POST /audit/auditInfo/audit` body `{ids:[id...], auditStatus:"1"|"2", auditOption}`；auditStatus 字符串，1 通过 2 不通过；不通过时 auditOption 必填；通过可空。
- 行操作：
  - 详情：普通业务 `link + "&auditResult=" + auditResult` 跳转；operationType 19/20 弹窗显示 `businessDesc` 与 link query 中的 ossId 附件（`GET /system/oss/listByIds/{ossId}`）。
  - 审核：行 `auditResult == 0` 显示（注意工具栏提交校验存在 auditResult != 1 矛盾，联调确认；实现时可按待审核状态显示审核按钮并在提交时按后端实际规则处理）。
  - 轨迹：`GET /audit/auditNode/queryAuditTrajectory` params `{auditId: row.auditId}` → 返回对象 `{id,businessName,businessDesc,initiatorUserName,businessAuditTrajectoryList:[{auditUserNameList[],actualAuditName,auditOption,auditTime,auditResult}]}`（压测响应层级，可能为 data）。
- 导出：`POST /audit/auditInfo/export`（form-urlencoded，isEncrypt 明文）→ 下载。
- 可选「我的待办/我的申请」：`GET /message/message/todolist`、`GET /audit/auditInfo/myApplyList`、`GET /message/message/businessType`；暂不作为首期重点。

### 3.7 学生管理（管理 Tab）

- 列表：`GET /system/user/listStudent`，参数：
  `{pageNum:1,pageSize:10,userName,phonenumber,status,schoolId,collegeId,majorId,classId,grade,classifyIds:[],userType:"1",params:{beginTime,endTime}}`
  - 筛选：姓名/学号 userName、手机号 phonenumber、状态（字典 sys_status）、创建时间范围（params.beginTime/endTime）、院系 collegeId（`/teach/college/queryCollegeNameList?schoolId=`）、专业 majorId（`/teach/major/queryMajorNameList?collegeId=`）、班级 classId（`/teach/class/queryClassNameList?majorId=`）、年级 grade（字典 grade_type）；pclFlag 时额外学校筛选项（`/system/school/queryBySchoolName`）。
  - 返回 `{rows,total}`；行字段：userId/nickName/userName/sex/identity/campusName/collegeName/majorName/grade/className/integrityValue/hours/score/creditHour/status/schoolId/userType。
  - 表格列：姓名、学号、性别（sys_user_sex）、政治面貌（user_identity）、校区、院系、专业、年级、班级、诚信值、学时/学分（hours+"/"+score）、状态（sys_status）。
- 行操作（均 userId!==1）：
  - 修改：先 `GET /system/user/student/{userId}` → data.user；提交 `PUT /system/user`。
  - 删除：确认 → `DELETE /system/user/{id}`（支持逗号多个 id）。
  - 重置密码：弹窗 → `PUT /system/user/resetPwd` body `{userId, userType, password}`。
  - 成绩单：外部/应用内打开成绩单页面（可按 WebView/外部链接，或后续）。
- 新增：`POST /system/user`；新增默认：`{userType:"1", status:"0", nation:"1", sex:"0", identity:"0", postIds:[], roleIds:[]}`。
- 新增/编辑表单字段：
  - nickName 姓名必填（≤30）
  - userName 学号必填（2~20）
  - classId 班级必填（远程搜索 `/teach/class/queryClassList {schoolId, className, classId}` → rows；onChange 写 changeClassId）
  - sex 性别必填（sys_user_sex）
  - nation 民族（user_nation）
  - identity 政治面貌（user_identity）
  - phonenumber 手机（正则 `/^1[3|4|5|6|7|8|9][0-9]\d{8}$/`）
  - email 邮箱（type email）
  - qqAccount QQ（≤15）、wxAccount 微信（≤50）
  - password/confirmPassword 仅新增：8~20 位且至少包含大小写字母、数字、特殊符号；两次一致
  - status 状态（仅编辑，sys_status）
- 批量操作：
  - 批量删除：`DELETE /system/user/{userIds}`。
  - 导出：`POST /system/user/exportStudentExcel`（form-urlencoded，isEncrypt 明文，参数为 queryParams；成功后提示去导出管理下载）。
  - 导入：`POST /system/user/importStudent`（multipart file，直接带 Bearer token）；模板 `GET /system/config/configKey/template_student` → msg 为 ossId，下载 `/system/oss/download/{ossId}`。
  - 成绩单批量导出（`POST /system/recordDetails/exportBatchReportCardPdf` + 上传 zip）实现复杂，可后置或简化。
- 初始化配置：`GET /system/config/configKey/sys.user.studentPassword`（默认密码提示，可选用）。

## 4. 模块与文件规划

### 4.1 核心改造
- `lib/core/network/api_backend.dart`（ApiBackend + label/fromName）
- `lib/core/config/app_config.dart`（adminApiBaseUrl、baseUrlFor）
- `lib/core/network/api_client.dart`（baseUrlResolver + 请求级 baseUrl 覆盖拦截器）
- `lib/app/providers/app_providers.dart`（resolver）
- `lib/core/storage/app_storage.dart`（账号缓存 key 按复合键隔离）
- `lib/modules/auth/domain/saved_account.dart`、`user_brief.dart`（permissions）
- `lib/modules/auth/state/session_controller.dart`、`accounts_controller.dart`
- `lib/modules/auth/data/auth_api.dart`（后台登录/验证码/学校/getInfo/logout baseUrl 支持）
- `lib/modules/auth/ui/login_page.dart`（@ 模式切换、后台登录、后台标识）
- `lib/app/pages/root_gate.dart`、`lib/app/shell/admin_root_shell.dart`
- `lib/modules/about/ui/accounts_page.dart`（后台标识/复合键）
- `lib/core/services/oss_service.dart`、`qr_preview.dart`、`create_activity_page.dart`（baseUrl 动态化、OSS 缓存维度）

### 4.2 新增 admin 模块
```
lib/modules/admin/
  data/
    admin_common_api.dart      # 字典、分类、院系/专业/班级、部门、流程、用户搜索、学校
    admin_activity_api.dart    # 活动/志愿/成员/成绩/报告/评价/审核/审核管理
    admin_student_api.dart     # 学生管理
  domain/
    admin_models.dart          # 后台列表行、详情扩展、字典、审批、学生、表单选项
  state/
    admin_activity_controller.dart
    admin_activity_detail_controller.dart
    admin_todo_controller.dart
    admin_student_controller.dart
  ui/
    admin_activity_page.dart        # 活动 Tab：素质拓展/志愿公益 二级切换，列表+筛选+行操作
    admin_activity_detail_page.dart # 详情：头部+tab(基本信息/报名/成绩/完结报告/评价/已删除)
    admin_activity_form_page.dart   # 创建/编辑（志愿/素质拓展）
    admin_todo_page.dart            # 审批列表+审核弹窗+轨迹+详情跳转
    admin_manage_page.dart          # 管理入口：学生管理
    admin_student_page.dart         # 学生列表、筛选、编辑弹窗、重置密码
    widgets/...                     # 共用筛选栏、字典标签、日期范围等
```
- 复用现有：`ActivityStatus`、字典标签/状态 chip、`ActivityIndicator`、`AppPageScaffold`/`AppSubpageScaffold`、`AppSection`/`AppListRow`、`AppButton`、`PressSurface`、`KeyedAnimatedList`、`PullToRefresh`、`PageAutoRefresh`、`showAppSheet`/`showAppConfirm`/`ToastService`、`ImageUploadNotDelete` 等价的上传实现（现有 OssService/upload）。
- 创建/编辑策略：优先复用现有 `create_activity_page.dart` 的字段组件与表单逻辑，抽取公有字段组件，增加后台模式参数（接口已基本一致：POST/PUT `/activity/volunteer`、`/activity/activityInfo`）；若耦合过大，新建 `admin_activity_form_page.dart` 并参考其 picker/校验。
- 缓存：后台控制器缓存 key 需包含 `backend+userId` 或挂在登录账号命名空间下。

## 5. 分阶段实施与验证

1. 核心登录/会话/Shell/账号标识（含 `@` 模式、验证码/学校动态切换、后台保存切换）→ `flutter analyze` + 手测登录。
2. 后台活动/志愿列表 + 详情（基本信息、报名、成绩、报告、评价、已删除）+ 审核/完结/取消/删除/推荐/轨迹 → 手测。
3. 审批待办页（列表/筛选/审核/轨迹/详情跳转/导出）。
4. 学生管理（列表筛选、编辑/新增、重置密码、删除、导入导出）。
5. 活动创建/编辑（志愿 + 素质拓展，含暂存/草稿/复制）。
6. 收尾：公共组件复用、错误提示、空态、加载态、骨架屏、刷新一致、`flutter analyze` + `flutter test`。

## 6. 待联调确认点
- 字典值（node_status、activity_sign_status、data_source、checkin_flag、sign_up_audit 等）运行时从 `/system/dict/data/type/{type}` 拉取，避免硬编码。
- 审核管理 `auditResult` 待审值与按钮条件矛盾（行 auditResult==0 vs 提交校验 !=1）需用真实账号验证。
- 补录人员 `GET /activity/member`、批量删除 `/delete/{memberIds}/{activityId}`、审核轨迹响应层级等按真实接口返回确认。
- 后台 `/getInfo` 的 permissions/roles、schoolAdministrator 等字段以真实返回为准。
- 管理页「更多板块」暂未提供，占位后续补充。
