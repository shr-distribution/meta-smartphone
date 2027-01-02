#!/bin/sh
# SM-T713: the processor settings LineageOS 18.1 makes in init.qcom.power.rc once Android has started.
#
# The kernel starts with the performance governor, and the vendor changes that on dev.bootcomplete=1, which Android's
# SystemServer sets and Halium does not run. All cores then stayed at 1.4 and 1.8 GHz for good, and two of the eight
# were off. Not done by setting that property: the same block also sets lowmemorykiller and process_reclaim limits
# meant for Android's own apps.
w() { [ -w "$1" ] && echo "$2" > "$1" 2>/dev/null || echo "not set: $1"; }

C=/sys/devices/system/cpu; K=/proc/sys/kernel
G=$C/cpu0/cpufreq; w $G/scaling_governor interactive; I=$G/interactive; [ -d $I ] || I=$C/cpufreq/interactive
w $I/go_hispeed_load 80; w $I/timer_rate 20000; w $I/io_is_busy 0; w $I/min_sample_time 40000; w $G/scaling_min_freq 691200
w $I/above_hispeed_delay 59000; w $I/hispeed_freq 1305600; w $I/target_loads "1 691200:80"
w $I/use_sched_load 1; w $I/use_migration_notif 1
G=$C/cpu4/cpufreq; w $G/scaling_governor interactive; I=$G/interactive; [ -d $I ] || I=$C/cpufreq/interactive
w $I/go_hispeed_load 85; w $I/timer_rate 20000; w $I/io_is_busy 0; w $I/min_sample_time 40000
w $G/scaling_min_freq 883200; w $I/max_freq_hysteresis 60000; w $I/hispeed_freq 1382400
w $I/above_hispeed_delay "19000 1382400:39000"; w $I/target_loads "85 1382400:90 1747200:80"
w $I/use_sched_load 1; w $I/use_migration_notif 1
w $K/sched_freq_inc_notify 50000; w $K/sched_freq_dec_notify 50000; w $K/sched_small_task 30
w $K/sched_window_stats_policy 2; w $K/sched_ravg_hist_size 5; w $K/power_aware_timer_migration 1
w $K/sched_grp_upmigrate 130; w $K/sched_grp_downmigrate 110; w $K/sched_enable_thread_grouping 1
for c in 0 1 2 3 4 5 6 7; do [ -d $C/cpu$c ] || continue; w $C/cpu$c/sched_mostly_idle_load 20; w $C/cpu$c/sched_mostly_idle_nr_run 3; done
w /sys/module/lpm_levels/parameters/lpm_prediction 1
# All eight cores, with core_ctl taking the big ones it does not need offline again.
for c in 4 5 6 7; do [ "$(cat $C/cpu$c/online)" = 1 ] || w $C/cpu$c/online 1; done
O=$C/cpu4/core_ctl; w $O/max_cpus 4; w $O/min_cpus 2; w $O/busy_up_thres 68; w $O/busy_down_thres 40; w $O/offline_delay_ms 100; w $O/is_big_cluster 1
exit 0
