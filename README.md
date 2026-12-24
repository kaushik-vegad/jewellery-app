# My Jewellery

Flutter app for orders, stock, purchases, payments and profit.

| Build | What it does |
|---|---|
| Without the two Supabase secrets | Trial version with sample data, saved only on that phone |
| With the two secrets | Real shop: sign in, and all phones share the same records |

## Upload this version

Copy the ZIP to the server, then on the server:

```bash
cd ~/projects && unzip -o ~/jewellery-app.zip && cd jewellery-app
git add -A && git commit -m "Connected app 0.2" && git push
```

GitHub builds the APK in about 5 minutes: **Actions > Build APK > my-jewellery-apk**.

## Connect the online database (once)

1. On supabase.com create a free project. Pick a region close to you and save the database password somewhere safe.
2. **SQL Editor > New query**: paste all of `supabase/setup.sql` and press **Run**.
3. **Authentication > Users > Add user**: add each person with an email and password, and tick **Auto Confirm User**.
4. Turn off new sign-ups in the Authentication sign-in settings. Nobody else can see the shop even if it is on, but it is tidier.
5. **SQL Editor**: paste `supabase/people.sql`, change the emails and names, and press **Run**.
6. On GitHub, **Settings > Secrets and variables > Actions > New repository secret**, add:
   - `SUPABASE_URL`: the project URL, like `https://abcd.supabase.co`
   - `SUPABASE_KEY`: the **publishable** key, from **Settings > API Keys** in Supabase
7. On GitHub, **Actions > Build APK > Run workflow**. Install the new APK and sign in.

Never put the **secret** key in GitHub or in the app. Only the backup below uses it.

## Signing key (once, before real use)

With this key, new versions install over the old one:

```bash
sudo apt install -y openjdk-17-jre-headless
cd ~ && keytool -genkeypair -keystore jewellery.keystore -storetype PKCS12 \
  -alias androiddebugkey -storepass android -keypass android \
  -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=My Jewellery"
base64 -w0 jewellery.keystore
```

Keep the alias and password as they are; the file itself is the secret. Add the long text on GitHub as the secret `KEYSTORE_BASE64`, and keep a copy of `jewellery.keystore` somewhere safe. Uninstall the old app one last time after this.

## Daily backup (before real use)

The free Supabase plan has no automatic backups. On the server, create a private settings file with `nano ~/.jewellery-backup`:

```
SUPABASE_URL=https://abcd.supabase.co
SUPABASE_SECRET_KEY=paste the secret key here
```

Then:

```bash
chmod 600 ~/.jewellery-backup
python3 ~/projects/jewellery-app/server/backup.py
(crontab -l 2>/dev/null; echo "30 2 * * * python3 $HOME/projects/jewellery-app/server/backup.py >> $HOME/jewellery-backup.log 2>&1") | crontab -
```

## Where things are

- `lib/data.dart`: records and all calculations. `shopName` is near the top.
- `lib/sync.dart`: online saving and the copy on the phone
- `lib/home.dart`, `orders.dart`, `stock.dart`, `more.dart`: screens
- `lib/widgets.dart`: colours and shared parts
- `supabase/`: database setup and who may sign in
- `test/`: checks that run on every build
