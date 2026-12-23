package io.nekohasekai.sagernet.database

import android.database.sqlite.SQLiteCantOpenDatabaseException
import io.nekohasekai.sagernet.R
import io.nekohasekai.sagernet.aidl.TrafficData
import io.nekohasekai.sagernet.fmt.AbstractBean
import io.nekohasekai.sagernet.ktx.Logs
import io.nekohasekai.sagernet.ktx.app
import io.nekohasekai.sagernet.ktx.applyDefaultValues
import java.io.IOException
import java.sql.SQLException
import java.util.*


object ProfileManager {

    interface Listener {
        suspend fun onAdd(profile: ProxyEntity)
        suspend fun onUpdated(data: List<TrafficData>)
        suspend fun onUpdated(profile: ProxyEntity, noTraffic: Boolean)
        suspend fun onRemoved(groupId: Long, profileId: Long)
    }

    interface RuleListener {
        suspend fun onAdd(rule: RuleEntity)
        suspend fun onUpdated(rule: RuleEntity)
        suspend fun onRemoved(ruleId: Long)
        suspend fun onCleared()
    }

    private val listeners = ArrayList<Listener>()
    private val ruleListeners = ArrayList<RuleListener>()

    suspend fun iterator(what: suspend Listener.() -> Unit) {
        synchronized(listeners) {
            listeners.toList()
        }.forEach { listener ->
            what(listener)
        }
    }

    suspend fun ruleIterator(what: suspend RuleListener.() -> Unit) {
        val ruleListeners = synchronized(ruleListeners) {
            ruleListeners.toList()
        }
        for (listener in ruleListeners) {
            what(listener)
        }
    }

    fun addListener(listener: Listener) {
        synchronized(listeners) {
            listeners.add(listener)
        }
    }

    fun removeListener(listener: Listener) {
        synchronized(listeners) {
            listeners.remove(listener)
        }
    }

    fun addListener(listener: RuleListener) {
        synchronized(ruleListeners) {
            ruleListeners.add(listener)
        }
    }

    fun removeListener(listener: RuleListener) {
        synchronized(ruleListeners) {
            ruleListeners.remove(listener)
        }
    }

    suspend fun createProfile(groupId: Long, bean: AbstractBean): ProxyEntity {
        bean.applyDefaultValues()

        val profile = ProxyEntity(groupId = groupId).apply {
            id = 0
            putBean(bean)
            userOrder = SagerDatabase.proxyDao.nextOrder(groupId) ?: 1
        }
        profile.id = SagerDatabase.proxyDao.addProxy(profile)
        iterator { onAdd(profile) }
        return profile
    }

    suspend fun updateProfile(profile: ProxyEntity) {
        SagerDatabase.proxyDao.updateProxy(profile)
        iterator { onUpdated(profile, false) }
    }

    suspend fun updateProfile(profiles: List<ProxyEntity>) {
        SagerDatabase.proxyDao.updateProxy(profiles)
        profiles.forEach {
            iterator { onUpdated(it, false) }
        }
    }

    suspend fun updateTraffic(profileId: Long, rx: Long, tx: Long) {
        SagerDatabase.proxyDao.updateTraffic(profileId, rx, tx)
    }

    suspend fun resetTraffic(profileIds: LongArray) {
        if (profileIds.isNotEmpty()) {
            SagerDatabase.proxyDao.resetTraffic(profileIds)
        }
    }

    suspend fun deleteProfile2(groupId: Long, profileId: Long) {
        if (SagerDatabase.proxyDao.deleteById(profileId) == 0) return
        if (DataStore.selectedProxy == profileId) {
            DataStore.selectedProxy = 0L
        }
    }

    suspend fun deleteProfile(groupId: Long, profileId: Long) {
        if (SagerDatabase.proxyDao.deleteById(profileId) == 0) return
        if (DataStore.selectedProxy == profileId) {
            DataStore.selectedProxy = 0L
        }
        iterator { onRemoved(groupId, profileId) }
        if (SagerDatabase.proxyDao.countByGroup(groupId) > 1) {
            GroupManager.rearrange(groupId)
        }
    }

    fun getProfile(profileId: Long): ProxyEntity? {
        if (profileId == 0L) return null
        return try {
            SagerDatabase.proxyDao.getById(profileId)
        } catch (ex: SQLiteCantOpenDatabaseException) {
            throw IOException(ex)
        } catch (ex: SQLException) {
            Logs.w(ex)
            null
        }
    }

    fun getProfiles(profileIds: List<Long>): List<ProxyEntity> {
        if (profileIds.isEmpty()) return listOf()
        return try {
            SagerDatabase.proxyDao.getEntities(profileIds)
        } catch (ex: SQLiteCantOpenDatabaseException) {
            throw IOException(ex)
        } catch (ex: SQLException) {
            Logs.w(ex)
            listOf()
        }
    }

    // postUpdate: post to listeners, don't change the DB

    suspend fun postUpdate(profileId: Long, noTraffic: Boolean = false) {
        postUpdate(getProfile(profileId) ?: return, noTraffic)
    }

    suspend fun postUpdate(profile: ProxyEntity, noTraffic: Boolean = false) {
        iterator { onUpdated(profile, noTraffic) }
    }

    suspend fun postUpdate(data: List<TrafficData>) {
        if (data.isEmpty()) return
        iterator { onUpdated(data) }
    }

    suspend fun createRule(rule: RuleEntity, post: Boolean = true): RuleEntity {
        rule.userOrder = SagerDatabase.rulesDao.nextOrder() ?: 1
        rule.id = SagerDatabase.rulesDao.createRule(rule)
        if (post) {
            ruleIterator { onAdd(rule) }
        }
        return rule
    }

    suspend fun updateRule(rule: RuleEntity) {
        SagerDatabase.rulesDao.updateRule(rule)
        ruleIterator { onUpdated(rule) }
    }

    suspend fun deleteRule(ruleId: Long) {
        SagerDatabase.rulesDao.deleteById(ruleId)
        ruleIterator { onRemoved(ruleId) }
    }

    suspend fun deleteRules(rules: List<RuleEntity>) {
        SagerDatabase.rulesDao.deleteRules(rules)
        ruleIterator {
            rules.forEach {
                onRemoved(it.id)
            }
        }
    }

    suspend fun getRules(): List<RuleEntity> {
        var rules = SagerDatabase.rulesDao.allRules()
        if (rules.isEmpty() && !DataStore.rulesFirstCreate) {
            DataStore.rulesFirstCreate = true
            DataStore.stunRuleDefaultAdded = true
            DataStore.adsRuleDefaultEnabled = true
            DataStore.trackerRuleDefaultAdded = true
            DataStore.tencentDirectRuleDefaultAdded = true
            DataStore.tencentDirectRuleV2 = true
            DataStore.tencentDirectRuleV3 = true
            DataStore.tencentDirectRuleV4 = true
            DataStore.tencentDirectRuleV5 = true
            createRule(
                RuleEntity(
                    name = "屏蔽 STUN 端口 3478/5349/19302（WebRTC 防泄露）",
                    network = "udp",
                    port = "3478\n5349\n19302",
                    outbound = -2,
                    enabled = true
                )
            )
            createRule(
                RuleEntity(
                    name = app.getString(R.string.route_opt_block_quic),
                    network = "udp",
                    protocol = "quic",
                    outbound = -2
                )
            )
            createRule(
                RuleEntity(
                    name = app.getString(R.string.route_opt_block_ads),
                    domains = "domain:adservice.google.com\ndomain:admob.com\ndomain:doubleclick.net\ndomain:pangolin-sdk-toutiao.com",
                    ruleset = "geosite-category-ads-all",
                    outbound = -2,
                    enabled = true
                )
            )
            createRule(
                RuleEntity(
                    name = "屏蔽跟踪器",
                    domains = "domain:appcenter.ms\ndomain:firebase.io\ndomain:crashlytics.com\ndomain:google-analytics.com\ndomain:googletagmanager.com\ndomain:app-measurement.com\ndomain:doubleclick.net\ndomain:appsflyer.com\ndomain:adjust.com\ndomain:branch.io\ndomain:sentry.io\ndomain:bugsnag.com\ndomain:mixpanel.com\ndomain:amplitude.com\ndomain:segment.io\ndomain:hotjar.com\ndomain:clarity.ms\nfull:connect.facebook.net",
                    outbound = -2,
                    enabled = true
                )
            )
            createRule(
                RuleEntity(
                    name = "腾讯直连",
                    domains = "domain:qq.com\ndomain:tencent.com\ndomain:wechat.com\ndomain:weixin.com\ndomain:qcloud.com\ndomain:myqcloud.com\ndomain:tencent-cloud.com\ndomain:tencent-cloud.net\ndomain:gtimg.com\ndomain:qpic.cn\ndomain:qlogo.cn\ndomain:idqqimg.com\ndomain:tenpay.com\ndomain:qqmail.com\ndomain:weiyun.com\ndomain:myapp.com\ndomain:smtcdns.net\ndomain:tencentcloud.com\ndomain:qq.cn\ndomain:tencentvideo.com\ndomain:qcloudcdn.com\ndomain:tencentsuite.com\ndomain:wechatpay.com\ndomain:tenpay.cn\ndomain:qqmusic.com\ndomain:tencentmusic.com\ndomain:kugou.com\ndomain:kuwo.cn\ndomain:douyu.com\ndomain:huya.com\ndomain:sogou.com\ndomain:qzone.com\ndomain:pengyou.com\ndomain:foxmail.com\ndomain:imqq.com\ndomain:servicewechat.com\ndomain:wxgateway.com\ndomain:wxcloudrun.com\ndomain:wxlivecdn.com\ndomain:qlivecdn.com\ndomain:gtimg.cn\ndomain:acimg.cn\ndomain:apcdns.net\ndomain:url.cn\ndomain:mmbizurl.cn\ndomain:weishi.com\ndomain:tencent.cn\ndomain:tencent.net\ndomain:wechatpay.cn\ndomain:qq.com.cn\ndomain:tencent.com.cn\ndomain:cdntip.com\ndomain:cdntips.com\ndomain:cdntips.net\ndomain:tencdns.net\ndomain:tencentcdn.com\ndomain:qcloudimg.com\ndomain:qcloudcos.com\ndomain:qcloudcos.cn\ndomain:tencentcos.com\ndomain:tencentcos.cn\ndomain:apdcdn.com\ndomain:apdcdn.net\ndomain:smtcdns.com\ndomain:tcdnlive.com\ndomain:tcdnvod.com\ndomain:tlivecdn.com\ndomain:txlivecdn.com\ndomain:dcloudlive.com\ndomain:dcloudvod.com\ndomain:cloudbase.cn\ndomain:cloudbase.net\ndomain:tcloudbase.com\ndomain:my-qcloud.com\ndomain:qcloudapps.com\ndomain:tencentcloudapi.com\ndomain:tencentyun.com\ndomain:dnspod.cn\ndomain:dnspod.com\ndomain:wegame.com\ndomain:wegame.com.cn\ndomain:gtgres.com\ndomain:gcloudsdk.com\ndomain:gcloudcs.com\ndomain:timibase.com\ndomain:qqgameapp.com\ndomain:yximg.cn\ndomain:codm.com\ndomain:midasbuy.com\ndomain:gameloop.com\ndomain:yuewen.com\ndomain:qidian.com\ndomain:onexmail.com\ndomain:tapd.cn\ndomain:tencentcs.com\ndomain:apigwtencent.com\ndomain:edgeone.app\ndomain:dnsv1.com\ngeosite:tencent",
                    outbound = -1,
                    enabled = true
                )
            )
            val fuckedCountry = mutableListOf("cn:中国")
            if (Locale.getDefault().country != Locale.CHINA.country) {
                // 非中文用户
                fuckedCountry += "ir:Iran"
                fuckedCountry += "ru:Russia"
            }
            for (c in fuckedCountry) {
                val country = c.substringBefore(":")
                val displayCountry = c.substringAfter(":")
                //
                if (country == "cn") createRule(
                    RuleEntity(
                        name = app.getString(R.string.route_play_store, displayCountry),
                        domains = listOf(
                            "geosite:google-play",
                            "geosite:google@cn",
                            "domain:googleapis.cn",
                            "domain:gvt1.com",
                            "domain:gvt2.com",
                            "domain:gvt3.com",
                            "domain:gvt5.com",
                            "domain:gvt6.com",
                            "domain:gvt7.com",
                            "domain:gvt9.com",
                            "domain:gvt1-cn.com",
                            "domain:gvt2-cn.com",
                            "domain:googleusercontent.com",
                            "domain:play.googleapis.com",
                            "domain:android.clients.google.com",
                            "domain:playstoregatewayadapter-pa.googleapis.com",
                            "domain:firebaselogging-pa.googleapis.com",
                            "domain:ggpht.com",
                            "domain:xn--ngstr-lra8j.com",
                            "domain:xn--ngstr-cn-8za9o.com"
                        ).joinToString("\n"),
                        packages = setOf(
                            "com.android.vending",
                            "com.google.android.gms",
                            "com.google.android.gsf",
                        )
                    ), true
                )
                createRule(
                    RuleEntity(
                        name = app.getString(R.string.route_bypass_domain, displayCountry),
                        domains = "geosite:$country",
                        outbound = -1
                    ), false
                )
                createRule(
                    RuleEntity(
                        name = app.getString(R.string.route_bypass_ip, displayCountry),
                        ip = "geoip:$country",
                        outbound = -1
                    ), false
                )
            }
            rules = SagerDatabase.rulesDao.allRules()
        } else if (rules.isNotEmpty()) {
            // Auto-enrich existing Play Store rules for existing users without resetting DB
            var needReload = false
            rules.forEach { rule ->
                val isPlayStoreRule = rule.domains.contains("googleapis.cn") || rule.packages.contains("com.android.vending")
                if (isPlayStoreRule) {
                    var changed = false
                    if (!rule.domains.contains("playstoregatewayadapter-pa.googleapis.com") || !rule.packages.contains("com.google.android.gsf")) {
                        val currentDomains = rule.domains.split("\n").map { it.trim() }.filter { it.isNotBlank() }
                        val newDomains = listOf(
                            "geosite:google-play",
                            "geosite:google@cn",
                            "domain:googleapis.cn",
                            "domain:gvt1.com",
                            "domain:gvt2.com",
                            "domain:gvt3.com",
                            "domain:gvt5.com",
                            "domain:gvt6.com",
                            "domain:gvt7.com",
                            "domain:gvt9.com",
                            "domain:gvt1-cn.com",
                            "domain:gvt2-cn.com",
                            "domain:googleusercontent.com",
                            "domain:play.googleapis.com",
                            "domain:android.clients.google.com",
                            "domain:playstoregatewayadapter-pa.googleapis.com",
                            "domain:firebaselogging-pa.googleapis.com",
                            "domain:ggpht.com",
                            "domain:xn--ngstr-lra8j.com",
                            "domain:xn--ngstr-cn-8za9o.com"
                        )
                        rule.domains = (currentDomains + newDomains).distinct().joinToString("\n")
                        rule.packages = rule.packages + setOf(
                            "com.android.vending",
                            "com.google.android.gms",
                            "com.google.android.gsf",
                        )
                        changed = true
                    }
                    // Strip legacy injected system download manager packages so domestic DownloadManager downloads are not hijacked
                    if (rule.domains.contains("googleapis.cn") &&
                        (rule.packages.contains("com.android.providers.downloads") || rule.packages.contains("com.android.providers.downloads.ui"))
                    ) {
                        rule.packages = rule.packages - setOf(
                            "com.android.providers.downloads",
                            "com.android.providers.downloads.ui",
                        )
                        changed = true
                    }
                    if (changed) {
                        SagerDatabase.rulesDao.updateRule(rule)
                        needReload = true
                    }
                }
            }
            if (needReload) {
                rules = SagerDatabase.rulesDao.allRules()
            }
            val stunRule = rules.firstOrNull {
                it.outbound == -2L && it.network.contains("udp") &&
                    it.port.split(",", "\n").map { p -> p.trim() }.contains("3478")
            }
            if (stunRule != null) {
                val ports = stunRule.port.split(",", "\n")
                    .map { p -> p.trim() }.filter { p -> p.isNotEmpty() }.toMutableSet()
                val before = ports.toSet()
                ports.addAll(listOf("3478", "5349", "19302"))
                if (ports != before || stunRule.name.contains("3478（")) {
                    stunRule.port = ports.joinToString("\n")
                    stunRule.name = "屏蔽 STUN 端口 3478/5349/19302（WebRTC 防泄露）"
                    SagerDatabase.rulesDao.updateRule(stunRule)
                    rules = SagerDatabase.rulesDao.allRules()
                }
            } else if (!DataStore.stunRuleDefaultAdded) {
                val firstOrder = rules.minOfOrNull { it.userOrder } ?: 1L
                SagerDatabase.rulesDao.createRule(
                    RuleEntity(
                        name = "屏蔽 STUN 端口 3478/5349/19302（WebRTC 防泄露）",
                        network = "udp",
                        port = "3478\n5349\n19302",
                        outbound = -2,
                        enabled = true,
                        userOrder = firstOrder - 1
                    )
                )
                rules = SagerDatabase.rulesDao.allRules()
            }
            DataStore.stunRuleDefaultAdded = true
            if (!DataStore.adsRuleDefaultEnabled) {
                val adsRule = rules.firstOrNull {
                    it.outbound == -2L && it.ruleset.contains("category-ads-all")
                }
                if (adsRule != null) {
                    if (!adsRule.enabled) {
                        adsRule.enabled = true
                        SagerDatabase.rulesDao.updateRule(adsRule)
                    }
                } else {
                    val firstOrder = rules.minOfOrNull { it.userOrder } ?: 1L
                    SagerDatabase.rulesDao.createRule(
                        RuleEntity(
                            name = app.getString(R.string.route_opt_block_ads),
                            domains = "domain:adservice.google.com\ndomain:admob.com\ndomain:doubleclick.net\ndomain:pangolin-sdk-toutiao.com",
                            ruleset = "geosite-category-ads-all",
                            outbound = -2,
                            enabled = true,
                            userOrder = firstOrder - 1
                        )
                    )
                }
                DataStore.adsRuleDefaultEnabled = true
                rules = SagerDatabase.rulesDao.allRules()
            }
            if (!DataStore.trackerRuleDefaultAdded) {
                val trackerDomains = "domain:appcenter.ms\ndomain:firebase.io\ndomain:crashlytics.com\ndomain:google-analytics.com\ndomain:googletagmanager.com\ndomain:app-measurement.com\ndomain:doubleclick.net\ndomain:appsflyer.com\ndomain:adjust.com\ndomain:branch.io\ndomain:sentry.io\ndomain:bugsnag.com\ndomain:mixpanel.com\ndomain:amplitude.com\ndomain:segment.io\ndomain:hotjar.com\ndomain:clarity.ms\nfull:connect.facebook.net"
                val existing = rules.firstOrNull {
                    it.outbound == -2L && it.domains.contains("appcenter.ms")
                }
                if (existing != null) {
                    val merged = (existing.domains.split("\n") + trackerDomains.split("\n"))
                        .map { it.trim() }.filter { it.isNotBlank() }.distinct()
                    existing.domains = merged.joinToString("\n")
                    existing.enabled = true
                    SagerDatabase.rulesDao.updateRule(existing)
                } else {
                    val firstOrder = rules.minOfOrNull { it.userOrder } ?: 1L
                    SagerDatabase.rulesDao.createRule(
                        RuleEntity(
                            name = "屏蔽跟踪器",
                            domains = trackerDomains,
                            outbound = -2,
                            enabled = true,
                            userOrder = firstOrder - 1
                        )
                    )
                }
                DataStore.trackerRuleDefaultAdded = true
                rules = SagerDatabase.rulesDao.allRules()
            }
            if (!DataStore.tencentDirectRuleV5) {
                val tencentDomains = "domain:qq.com\ndomain:tencent.com\ndomain:wechat.com\ndomain:weixin.com\ndomain:qcloud.com\ndomain:myqcloud.com\ndomain:tencent-cloud.com\ndomain:tencent-cloud.net\ndomain:gtimg.com\ndomain:qpic.cn\ndomain:qlogo.cn\ndomain:idqqimg.com\ndomain:tenpay.com\ndomain:qqmail.com\ndomain:weiyun.com\ndomain:myapp.com\ndomain:smtcdns.net\ndomain:tencentcloud.com\ndomain:qq.cn\ndomain:tencentvideo.com\ndomain:qcloudcdn.com\ndomain:tencentsuite.com\ndomain:wechatpay.com\ndomain:tenpay.cn\ndomain:qqmusic.com\ndomain:tencentmusic.com\ndomain:kugou.com\ndomain:kuwo.cn\ndomain:douyu.com\ndomain:huya.com\ndomain:sogou.com\ndomain:qzone.com\ndomain:pengyou.com\ndomain:foxmail.com\ndomain:imqq.com\ndomain:servicewechat.com\ndomain:wxgateway.com\ndomain:wxcloudrun.com\ndomain:wxlivecdn.com\ndomain:qlivecdn.com\ndomain:gtimg.cn\ndomain:acimg.cn\ndomain:apcdns.net\ndomain:url.cn\ndomain:mmbizurl.cn\ndomain:weishi.com\ndomain:tencent.cn\ndomain:tencent.net\ndomain:wechatpay.cn\ndomain:qq.com.cn\ndomain:tencent.com.cn\ndomain:cdntip.com\ndomain:cdntips.com\ndomain:cdntips.net\ndomain:tencdns.net\ndomain:tencentcdn.com\ndomain:qcloudimg.com\ndomain:qcloudcos.com\ndomain:qcloudcos.cn\ndomain:tencentcos.com\ndomain:tencentcos.cn\ndomain:apdcdn.com\ndomain:apdcdn.net\ndomain:smtcdns.com\ndomain:tcdnlive.com\ndomain:tcdnvod.com\ndomain:tlivecdn.com\ndomain:txlivecdn.com\ndomain:dcloudlive.com\ndomain:dcloudvod.com\ndomain:cloudbase.cn\ndomain:cloudbase.net\ndomain:tcloudbase.com\ndomain:my-qcloud.com\ndomain:qcloudapps.com\ndomain:tencentcloudapi.com\ndomain:tencentyun.com\ndomain:dnspod.cn\ndomain:dnspod.com\ndomain:wegame.com\ndomain:wegame.com.cn\ndomain:gtgres.com\ndomain:gcloudsdk.com\ndomain:gcloudcs.com\ndomain:timibase.com\ndomain:qqgameapp.com\ndomain:yximg.cn\ndomain:codm.com\ndomain:midasbuy.com\ndomain:gameloop.com\ndomain:yuewen.com\ndomain:qidian.com\ndomain:onexmail.com\ndomain:tapd.cn\ndomain:tencentcs.com\ndomain:apigwtencent.com\ndomain:edgeone.app\ndomain:dnsv1.com\ngeosite:tencent"
                val existing = rules.firstOrNull {
                    it.outbound == -1L && (it.name == "腾讯直连" || it.domains.contains("domain:qq.com"))
                }
                if (existing != null) {
                    val merged = (existing.domains.split("\n") + tencentDomains.split("\n"))
                        .map { it.trim() }.filter { it.isNotBlank() }.distinct()
                    existing.domains = merged.joinToString("\n")
                    existing.enabled = true
                    SagerDatabase.rulesDao.updateRule(existing)
                } else {
                    val tencentRule = RuleEntity(
                        name = "腾讯直连",
                        domains = tencentDomains,
                        outbound = -1,
                        enabled = true,
                        userOrder = (rules.maxOfOrNull { it.userOrder } ?: 0L) + 1
                    )
                    tencentRule.id = SagerDatabase.rulesDao.createRule(tencentRule)
                    val ordered = SagerDatabase.rulesDao.allRules().toMutableList()
                    ordered.removeAll { it.id == tencentRule.id }
                    val knownBlockIndex = ordered.indexOfLast {
                        it.outbound == -2L && (it.port.contains("3478") ||
                            it.ruleset.contains("category-ads-all") ||
                            it.domains.contains("appcenter.ms"))
                    }
                    val insertAt = if (knownBlockIndex >= 0) knownBlockIndex + 1 else 0
                    ordered.add(insertAt, tencentRule)
                    ordered.forEachIndexed { index, rule ->
                        val newOrder = (index + 1).toLong()
                        if (rule.userOrder != newOrder) {
                            rule.userOrder = newOrder
                            SagerDatabase.rulesDao.updateRule(rule)
                        }
                    }
                }
                DataStore.tencentDirectRuleDefaultAdded = true
                DataStore.tencentDirectRuleV2 = true
                DataStore.tencentDirectRuleV3 = true
                DataStore.tencentDirectRuleV4 = true
                DataStore.tencentDirectRuleV5 = true
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules
    }

}
