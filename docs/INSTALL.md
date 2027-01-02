# Install

## iPhone, as a web app

This is the easiest way. It's free and doesn't expire.

1. Open https://ohaneil.github.io/resolution-tracker/ in Safari.
2. Open the page menu beside the address, then **Share > View More > Add to Home Screen > Add**.
3. Open Resolve from its new icon and set it up there. The Safari tab and the Home Screen app keep separate data.

It works with no connection after the first open, and offers an **Update** button when there's a new version.

Deleting the icon or clearing Safari's website data erases your goals, so use **Settings > Back up now** every week or two. The web app can't send reminders.

## Mac

Needs macOS 26 or later.

1. Download `Resolve-mac.zip` from [the latest release](https://github.com/ohaneil/resolution-tracker/releases/latest), unzip it, and drag Resolve into Applications.
2. Open it. macOS will say it can't check the app and won't open it. That's expected: Resolve isn't registered with Apple, which costs $99 a year.
3. If you're happy to trust it, open **System Settings > Privacy & Security**, scroll down to the message about Resolve, and click **Open Anyway**. You only do this once.

If you'd rather not, build it yourself with the steps below. The app runs in Apple's sandbox, which limits it to its own data and files you choose.

## Build the Mac app

1. Open `Resolve.xcodeproj` in Xcode. It was last built with Xcode 27.3.
2. Choose **Resolve** and **My Mac** at the top of the window, then press Command-R.

## Build the native iPhone app

The native app adds reminders, but with a free Apple Account it stops opening after 7 days. Most people will prefer the web app.

1. In Xcode, open **Settings > Accounts** and sign in with your Apple Account.
2. Select the Resolve target, then **Signing & Capabilities**, and choose your team.
3. Change the bundle identifier `app.resolve.personal` to one of your own. Pick it once: iOS treats a new identifier as a different app with no data.
4. Connect an iPhone on iOS 26 or later, choose it at the top of Xcode, and press Command-R. Turn on **Developer Mode** or trust your account if the phone asks.

Apple's [limits for free accounts](https://developer.apple.com/support/compare-memberships/), checked January 1, 2027: an installed app stops opening 7 days after it was signed, with 3 apps per device and 3 devices. To renew, export a backup, then run it from Xcode again **without deleting the app first**.

## Use two devices

Devices don't sync by themselves.

1. On one device, **Settings > Export a backup** or **Back up now**.
2. Send the file to the other device and open it from **Settings**.
3. Choose **Combine**, then do the same in the other direction.

Nothing is counted twice. If you edited the same thing on both, the newer edit wins. Update both apps first: older versions can't open newer files.
