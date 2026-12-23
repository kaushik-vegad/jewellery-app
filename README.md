# My Jewellery: trial version

Try the screens with sample data. **Nothing is saved after the app closes**, so keep using the notebook for real orders.

## 1. Put the code on your server

Create an empty **private** repository named `jewellery-app` on GitHub. Copy the ZIP from your computer to the server (use your own server address):

```bash
scp jewellery-app.zip ubuntu@YOUR_SERVER_IP:~/
```

If you log in with a key file, add `-i your-key-file` after `scp`. Then, on the server:

```bash
sudo apt install -y unzip
cd ~ && unzip jewellery-app.zip && cd jewellery-app
```

## 2. Let the server upload to this one repository

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
ssh-keygen -t ed25519 -f ~/.ssh/jewellery_app -N ""
cat ~/.ssh/jewellery_app.pub
```

On GitHub, open the repository, then **Settings > Deploy keys > Add deploy key**. Paste the line that was printed, tick **Allow write access** and save. Never share the other file, `jewellery_app` (without `.pub`).

## 3. Upload

Replace `YOUR_GITHUB_NAME` and the name and email:

```bash
git init -b main
git config user.name "Your Name"
git config user.email "you@example.com"
git config core.sshCommand "ssh -i ~/.ssh/jewellery_app -o IdentitiesOnly=yes"
git add .
git commit -m "Trial version"
git remote add origin git@github.com:YOUR_GITHUB_NAME/jewellery-app.git
git push -u origin main
```

## 4. Get the APK

1. On GitHub, open **Actions > Build APK** and wait for the green tick.
2. Open that run and download **my-jewellery-apk** under Artifacts.
3. Unzip it, send `app-release.apk` to both phones and install it.

If the run has a red cross, open the failed step and copy the last 30 lines of its log.

## 5. Signing key (optional for the trial, needed before real use)

With this key, new versions install over the old one. Do it once, on the server:

```bash
sudo apt install -y openjdk-17-jre-headless
cd ~ && keytool -genkeypair -keystore jewellery.keystore -storetype PKCS12 \
  -alias androiddebugkey -storepass android -keypass android \
  -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=My Jewellery"
base64 -w0 jewellery.keystore
```

The build expects exactly this alias and password, so do not change them. The file itself is the secret.

On GitHub, open **Settings > Secrets and variables > Actions > New repository secret**. Name it `KEYSTORE_BASE64` and paste the long text. Copy `jewellery.keystore` to a safe place too, and never send it to anyone.

Uninstall the trial app one last time after adding the key.

## Change the shop name

- Inside the app: `shopName` near the top of `lib/data.dart`
- Under the phone icon: `My Jewellery` in `.github/workflows/build-apk.yml`
