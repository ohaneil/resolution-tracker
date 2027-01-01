# Put Resolve on your iPhone and Mac

You need this Mac with Xcode, your iPhone on iOS 26 or later, and a free Apple Account. Nothing here costs money.

## Mac

1. Open `Resolve.xcodeproj` in Xcode.
2. Choose **Resolve** and **My Mac** at the top of the window, then press Command-R.
3. To keep it, choose **Product > Show Build Folder in Finder**, open `Products/Debug`, and drag `Resolve.app` into Applications.

The Mac copy is signed only for this Mac. The 7-day limit below is about iPhone.

## iPhone: the web app

This version never expires and is free.

1. On your iPhone, open https://ohaneil.github.io/resolution-tracker/ in Safari.
2. Open the page menu beside the address, then **Share > View More > Add to Home Screen > Add**.
3. Open Resolve from its new icon. Set it up there, not in the Safari tab: the two keep separate data.

It works with no connection after the first open. When there's a new version, it offers an **Update** button.

Your goals live only on the phone. Deleting the icon or clearing Safari's website data erases them, so use **Settings > Back up now** every week or two. It can't send reminders.

To try it on this Mac, run this from the project folder and open http://localhost:4173:

    python3 -m http.server 4173 --bind 127.0.0.1 --directory web

After changing any file in `web/`, run `node web/stamp.mjs`. Phones only notice an update when that version changes. Pushing to `main` then publishes it through GitHub Pages once its tests pass.

The app's code and address are public. Your goals are not: they stay on your phone, and backup files are ignored by git.

## iPhone: the native app, with the 7-day limit

1. In Xcode, open **Settings > Accounts** and sign in with your Apple Account.
2. Select the Resolve project, the Resolve target, then **Signing & Capabilities**. Choose your **Personal Team**.
3. If Xcode says the bundle identifier is taken, change `app.resolve.personal` to something of your own. Pick it once: iOS treats a new identifier as a different app with no data.
4. Connect the iPhone by cable, unlock it, and tap **Trust**.
5. Turn on **Settings > Privacy & Security > Developer Mode** if Xcode asks for it. The phone restarts.
6. Choose your iPhone at the top of Xcode and press Command-R.
7. If the iPhone says the developer isn't trusted, open **Settings > General > VPN & Device Management** and trust your account.

These steps have not been tried on your phone yet.

## Every 7 days

Apple's [limits for free accounts](https://developer.apple.com/support/compare-memberships/), checked January 1, 2027: an installed app stops opening 7 days after it was signed. You can have 3 apps per device and 3 devices.

To renew:

1. In Resolve, open **Settings > Export a backup** and save it to Files.
2. Connect the iPhone and press Command-R in Xcode.

Install over the top. **Don't delete the app first**, because deleting it deletes its data. Installing over it should keep your data, but the backup covers you if it doesn't.

## Bring your iPhone and Mac together

Resolve does not sync by itself.

1. On one device, **Settings > Export a backup**.
2. AirDrop the file to the other.
3. There, **Settings > Import a backup > Combine with what's here**.
4. Do the same in the other direction.

Nothing is counted twice. If you edited the same thing on both, the newer edit wins.
