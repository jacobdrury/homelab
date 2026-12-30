# openGym

Workout tracker at `https://opengym.lab.jacobdrury.com`. Upstream: [DuarteSantos8/openGym](https://github.com/DuarteSantos8/openGym).

## Connect a phone

1. Turn on Tailscale if the phone is away from home. The address is the same in both places.
2. Install openGym and choose **Connect to my server**.
3. Enter `https://opengym.lab.jacobdrury.com` and tap **Sign in with Authentik**.

If that sign-in fails, sign in from a browser. Then open Settings → Account → **Pair the mobile app** and enter the one-time code on the phone.

Workouts save on the phone while it is offline and sync when it can reach the server.

## Add a person

1. Create their user in Authentik and add it to the **openGym Users** group.
2. Add them to the tailnet if they need access away from home. Tailnet members can reach the whole Homelab VLAN under the current policy.

`authentik Admins` members can also sign in, and they become openGym admins. The first profile created is the owner.

## Restore a backup

A CronJob writes `/data` to `opengym/opengym-backup` on the scarif NFS export at 03:30 Central and keeps 14 archives. The archives contain the session signing key, so treat them as secrets. They do not protect against losing scarif, which also holds the live volume.

1. Turn off auto-sync for the `opengym` and `root` Argo CD Applications, then run `k -n opengym scale deploy/opengym --replicas=0`.
2. Start a pod as `99:100` that mounts both `opengym-data` and `opengym-backup`.
3. Empty `/data`, then run `tar -xzf /backup/<archive> -C /data`.
4. Delete the pod and turn auto-sync back on.

## Upgrade

Keep the `api` and `web` images on the same release.
