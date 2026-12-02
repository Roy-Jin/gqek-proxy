# 活动状态码与完结提交流程

## 状态码

来源：PC 管理端枚举 `https://gqpc.jxmediacenter.com/assets/enum.8ba0d4a1.js`（`enum` 模块）。

| 值 | 管理端文案 | App 文案 | 说明 |
|---|---|---|---|
| 0 | 草稿 | 草稿 | 草稿箱，列表默认不展示 |
| 1 | 待审核 | 待审核 | 创建后的审核阶段，仅此时可编辑活动 |
| 2 | 待报名 | 待报名 | 创建审核通过，报名未开始 |
| 3 | 正在报名 | 正在报名 | 报名进行中 |
| 4 | 等待开始 | 待开始 | 报名结束，活动未开始 |
| 5 | 正在进行 | 进行中 | 活动进行中 |
| 6 | 等待完结 | 等待完结 | 活动结束，等待提交完结报告 |
| 7 | 完结审核中 | 完结审核 | 完结报告已提交，等待审核 |
| 8 | 完结被驳回 | 完结被驳 | 完结报告被驳回，可重新提交 |
| 9 | 完结被拒绝 | 完结被拒 | 完结申请被拒绝，不可再次提交 |
| 10 | 已完结 | 已完结 | 完结审核通过 |
| 98 | 已取消 | 已取消 | 活动取消 |
| 99 | 被驳回 | 被驳回 | 创建/活动审核被驳回 |

App 端映射位置：`lib/modules/activity/domain/activity_models.dart` 的 `ActivityStatus.labels` / `toneOf`。

## 完结报告提交

首次提交（状态 6 → 7）：

```
POST /activity/activityInfo/finish
{
  "activityId": "...",
  "fund": 10,
  "reportContent": "...",
  "reportAttchment": "ossId1,ossId2"
}
```

完结被驳回后重新提交（状态 8 → 7）：

```
POST /activity/activityInfo/reApplyFinishActivity
{
  "activityId": "...",
  "fund": 10,
  "reportContent": "...",
  "reportAttchment": "ossId1,ossId2"
}
```

两个接口请求体一致。`reApplyFinishActivity` 已在 App 中接入并实测通过（状态 8 的活动重新提交后变为 7「完结审核」）。

相关接口：

```
GET /audit/auditInfo/queryActivityRejectReason      # 查询驳回原因
GET /activity/finishReport/queryByActivityId        # 查询已提交的完结报告
POST /activity/activityInfo/reApplyCreateActivity   # 创建被驳回后重新发起
```

## 客户端行为

- 状态 6 与 8 在活动详情页显示「活动结项 - 活动完结报告」入口。
- 状态 8 打开报告弹层时使用 `reApplyFinishActivity`，状态 6 使用 `finishActivity`。
- 完结报告至少需要一个有效附件；提交前通过 `/system/oss/listByIds` 校验附件是否仍然存在。
