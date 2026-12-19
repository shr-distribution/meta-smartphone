#!/bin/sh

echo "Waiting for container to come up ..."
lxc-wait -n android -s RUNNING

# Wait until the container is far enough along that libhybris has something to
# talk to, then let the rest of the stack start.
#
# There is no single property that says this on every device. This used to wait
# for sys.init_boot_completed, which a lot of Halium 9 bases never set at all;
# it was then changed to require a livedisplay service, which is a LineageOS HAL
# that plenty of bases simply do not ship - sargo has no livedisplay anywhere in
# system or vendor, so the loop span forever, android-system.service hit its
# start-post timeout and failed, and the device sat at the boot logo with a fully
# working Android container underneath. tenderloin had already run into this and
# forked this whole script just to wait on gralloc instead.
#
# So accept any of the signals that mean the graphics side is alive, rather than
# naming one HAL and hoping every device has it. What LuneOS actually needs is
# the composer/allocator, so hwcomposer or gralloc running is the real condition;
# livedisplay and sys.init_boot_completed stay as fallbacks for bases where those
# did work.
#
# The wait is bounded. The old loop was infinite, so a device that never produced
# the property could only fail by systemd killing start-post, which reports as a
# timeout with no indication of what was being waited for. Giving up here instead
# lets the rest of the stack try, and leaves the reason in the journal.
waited=0
timeout=120

while [ $waited -lt $timeout ]; do
	props=$(/usr/bin/getprop)

	if echo "$props" | grep -E "^\[init\.svc\.(vendor\.)?hwcomposer" | grep -q "\[running\]" ; then
		echo "Android hwcomposer service running"
		break
	fi

	if echo "$props" | grep -E "^\[init\.svc\.(vendor\.)?gralloc" | grep -q "\[running\]" ; then
		echo "Android gralloc service running"
		break
	fi

	if echo "$props" | grep "init.svc.*livedisplay" | grep -q "\[running\]" ; then
		echo "Android Livedisplay service running"
		break
	fi

	if [ "$(getprop sys.init_boot_completed)" = "1" ] ; then
		echo "Android reports boot completed"
		break
	fi

	echo "Checking for Android graphics services ..."
	sleep 1
	waited=$((waited + 1))
done

if [ $waited -ge $timeout ]; then
	echo "WARNING: no Android graphics service appeared within ${timeout}s;"
	echo "WARNING: continuing anyway - expect no display."
	echo "WARNING: services reported by the container were:"
	/usr/bin/getprop | grep "init.svc" | sed 's/^/WARNING:   /'
fi

sleep 1

# Tell vold the boot went well, as Android's framework does once it has booted
# (StorageManagerService calls commitChanges). Nothing here runs that
# framework, so on Android 10+ vold kept its checkpoint "possibly in progress"
# for ever, and anything that waits for the checkpoint to end waited too. On a
# Pixel 9a (tegu, CP3A.261005.005) that was Trusty's storageproxyd, which then
# dropped every write to secure storage ("Checkpoint in progress, dropping
# write"): the fingerprint HAL could not save a template and every enrolment
# ended in FINGERPRINT_ERROR_NO_SPACE. commitChanges also marks the boot slot as
# successful through IBootControl, as Android does after every good boot.
#
# In the background, so a vold that is slow or missing can neither hold up nor
# fail android-system.service. Skipped once vold reports it committed; on a
# base without the checkpoint command, vdc only prints an error.
if [ "$(getprop vold.checkpoint_committed)" != "1" ] &&
   lxc-attach -n android -- /system/bin/sh -c '[ -x /system/bin/vdc ]' 2>/dev/null; then
	(
		if lxc-attach -n android -- /system/bin/vdc checkpoint commitChanges; then
			echo "vold checkpoint committed"
		else
			echo "WARNING: vdc checkpoint commitChanges failed"
		fi
	) &
fi
