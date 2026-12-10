// Made from the recorded clips; the times are seconds into each video.
const TUTORIALS = [
 {
  "id": "install",
  "thumb": "Install Kaasi",
  "icon": "download",
  "hue": [
   "#2563eb",
   "#06b6d4"
  ],
  "title": "Install Kaasi",
  "short": "Download, install, and set up in a minute.",
  "description": "Kaasi comes straight from GitHub, not the Play Store. Here's how to get it on your phone and set it up.",
  "steps": [
   "On your phone, open the <a href=\"https://github.com/sameeramperera/Kaasi/releases/latest\">latest release</a> on GitHub.",
   "Under Assets, tap the file ending in <code>arm64-v8a.apk</code>. Not sure? <code>universal.apk</code> works on every phone.",
   "Open the download. If Android asks, allow your browser to install apps, then tap Install.",
   "Open Kaasi, tap Get started, pick your currency and add your accounts."
  ],
  "length": 21.0,
  "chapters": [
   {
    "at": 0.0,
    "label": "Download and install"
   },
   {
    "at": 7.4,
    "label": "Pick your currency"
   },
   {
    "at": 11.1,
    "label": "Add your accounts"
   },
   {
    "at": 16.3,
    "label": "Ready to go"
   }
  ]
 },
 {
  "id": "add-expense",
  "thumb": "Add an expense",
  "icon": "add",
  "hue": [
   "#7c3aed",
   "#2563eb"
  ],
  "title": "Add an expense",
  "short": "Tap +, type the amount, pick a category.",
  "description": "Most entries take three taps and an amount. Kaasi's keypad also does sums, like 1000+250.",
  "steps": [
   "Tap the + button at the bottom, then Add expense.",
   "Type the amount. The keypad does sums too, like 2000+450 or 3×150.",
   "Pick a category, and add who you paid if you like.",
   "Tap Save expense. Tap Undo on the message if it was a mistake."
  ],
  "length": 16.1,
  "chapters": [
   {
    "at": 0,
    "label": "Add an expense"
   },
   {
    "at": 2.4,
    "label": "Open a new expense"
   },
   {
    "at": 4.9,
    "label": "Type the amount, or a sum"
   },
   {
    "at": 11.1,
    "label": "Pick a category and save"
   },
   {
    "at": 13.0,
    "label": "Undo"
   }
  ]
 },
 {
  "id": "smart-capture",
  "thumb": "Smart capture",
  "icon": "sms",
  "hue": [
   "#0d9488",
   "#2563eb"
  ],
  "title": "How Smart capture works",
  "short": "Your bank's notifications become entries.",
  "description": "Banking apps already notify you about payments. With Smart capture on, Kaasi reads those notifications on your phone and puts each payment in Review for you to check.",
  "steps": [
   "Open Menu, then Smart capture.",
   "Tap Turn on, and allow notification access for Kaasi in Android's settings.",
   "When your bank notifies you about a payment, it appears in Review with the amount and shop filled in.",
   "Check the category and account, then tap Add. Or tap Ignore.",
   "A message Kaasi misreads? <a href=\"#tutorials\" data-open=\"templates\">Teach it with a template</a>."
  ],
  "length": 29.2,
  "chapters": [
   {
    "at": 0,
    "label": "How Smart capture works"
   },
   {
    "at": 4.7,
    "label": "Turn it on from the menu"
   },
   {
    "at": 11.8,
    "label": "Or from Settings"
   },
   {
    "at": 17.8,
    "label": "A payment comes in"
   },
   {
    "at": 22.8,
    "label": "It waits in Review"
   }
  ]
 },
 {
  "id": "review",
  "thumb": "Review payments",
  "icon": "inbox",
  "hue": [
   "#ea580c",
   "#db2777"
  ],
  "title": "Add payments from Review",
  "short": "One tap for each payment Kaasi found.",
  "description": "Review holds the payments Smart capture found. You decide what goes into your records.",
  "steps": [
   "Tap Review at the bottom. The badge shows how many are waiting.",
   "Check the amount, and switch between Out, In and Transfer if needed.",
   "Choose a category. Kaasi remembers it for that shop next time.",
   "Tap Add, or Ignore to skip it."
  ],
  "length": 14.6,
  "chapters": [
   {
    "at": 0,
    "label": "Add payments from Review"
   },
   {
    "at": 1.2,
    "label": "Payments found"
   },
   {
    "at": 6.2,
    "label": "Add an expense"
   },
   {
    "at": 9.7,
    "label": "Add income"
   }
  ]
 },
 {
  "id": "templates",
  "thumb": "Templates",
  "icon": "edit_note",
  "hue": [
   "#4f46e5",
   "#a855f7"
  ],
  "title": "Teach Kaasi your bank's messages",
  "short": "Make a template from one message.",
  "description": "Kaasi reads most bank messages on its own. When it gets one wrong, a template shows it exactly where the amount and the shop are.",
  "steps": [
   "Open Menu, Smart capture, then Templates, and tap +.",
   "Paste a message from your bank and tap Next.",
   "Kaasi marks the amount and the shop. Select any text to change what it is.",
   "Pick Money out or Money in, the account and a category, then save.",
   "Use Test a message to try one before it arrives."
  ],
  "sample": "<mark class=\"m-amount\">LKR 250,000.00</mark> credited to AC <mark class=\"m-link\">**1234</mark> for <mark class=\"m-party\">ABC Salary</mark> - <mark class=\"m-skip\">November</mark>\n<mark class=\"m-skip\">07/12/2026</mark> <mark class=\"m-skip\">08:55:55</mark>\nTo Inq Call <mark class=\"m-skip\">0123456789</mark>\nGet protected -Do not Share OTP",
  "legend": [
   [
    "m-amount",
    "Amount"
   ],
   [
    "m-party",
    "Paid to"
   ],
   [
    "m-skip",
    "Changes"
   ],
   [
    "m-link",
    "Linked account"
   ]
  ],
  "guide": [
   {
    "title": "Make the template",
    "icon": "sms",
    "steps": [
     "Copy the message from your bank's SMS. In Kaasi, open Menu, Smart capture, then Templates, and tap +.",
     "Paste it and tap <b>Next: mark the changing parts</b>. Kaasi marks the amount, <code>LKR 250,000.00</code>, and the parts that change every time: the date, the time and the phone number.",
     "Select <code>ABC Salary</code> and tap <b>Paid to</b>, so Review shows who paid you.",
     "Select <code>November</code> and tap <b>Changes</b>. Everything you leave unmarked must be the same next time, so without this December's message would not be caught.",
     "The message says <i>credited</i>, so Kaasi picks <b>Money in</b>. Name it, say Salary, choose the Salary category and tap <b>Save template</b>. Messages already waiting in Review that match are filled in too."
    ]
   },
   {
    "title": "Linked accounts",
    "icon": "credit_card",
    "steps": [
     "The message names the account as <code>AC **1234</code>. Link those digits to an account once, and every message with them goes to that account.",
     "Open Smart capture, then Linked accounts. Tap <b>+ ••1234</b> under Found in your messages, or <b>Link a number</b> and type <code>1234</code>.",
     "Pick the account, say your bank account, and tap Save. Payments waiting in Review with that number move to it.",
     "In a template, leave Received into on <b>By the number in the message</b>. Not linked yet? Tap <b>Link ••1234</b> right there."
    ]
   },
   {
    "title": "Rules",
    "icon": "tune",
    "steps": [
     "Rules tidy up every captured payment, with a template or without: when Paid to or the message has a word, Kaasi renames it and picks the category.",
     "Open Smart capture, then Rules, and tap <b>Add rule</b>.",
     "For example: when it has <code>UBER</code>, call it <code>Uber</code> and put it in Transport. Or when it has <code>ABC Salary</code>, put it in Salary.",
     "A template's own category wins over a rule, so use rules for the shops and templates for the message itself."
    ]
   },
   {
    "title": "Test a message",
    "icon": "science",
    "steps": [
     "Open Smart capture, then <b>Test a message</b>, and paste the message. Try next month's: change the amount, and November to December.",
     "As you type, Kaasi shows what catches it. <b>Caught by \"Salary\"</b> shows the amount, who from, the category and the account Review will get.",
     "<b>No template catches this</b> means Kaasi reads it the usual way. <b>Nothing catches this</b> means it would be ignored: tap <b>Make a template from it</b>.",
     "Tap <b>Fire notification</b> to send it through like a real one and see it in Review. In the browser, the button is <b>Fire it to Review</b>."
    ]
   }
  ],
  "length": 19.2,
  "chapters": [
   {
    "at": 0,
    "label": "Teach Kaasi your bank's messages"
   },
   {
    "at": 4.2,
    "label": "Paste a message"
   },
   {
    "at": 6.4,
    "label": "Kaasi marks it"
   },
   {
    "at": 9.2,
    "label": "Category and save"
   },
   {
    "at": 14.0,
    "label": "Test a message"
   }
  ]
 },
 {
  "id": "quick-split",
  "thumb": "Quick split",
  "icon": "call_split",
  "hue": [
   "#db2777",
   "#f59e0b"
  ],
  "title": "Split a bill with friends",
  "short": "Who had what, a bill to share, and who owes you.",
  "description": "Enter the bill, add who was there, and Kaasi works out each share, with tax and service split fairly. Only your share counts as your spending.",
  "steps": [
   "Open Menu, then Quick split, and enter the total.",
   "Add everyone who was there.",
   "If people had different things, turn on Each person had a different amount.",
   "On Check, tap Share the bill to send it to your friends as a picture.",
   "Who owes you, or who you owe when a friend paid, shows up in Lend &amp; borrow, to mark paid later."
  ],
  "length": 29.7,
  "chapters": [
   {
    "at": 0,
    "label": "Split a bill with friends"
   },
   {
    "at": 2.1,
    "label": "The bill"
   },
   {
    "at": 8.1,
    "label": "Who's in"
   },
   {
    "at": 10.2,
    "label": "Different amounts"
   },
   {
    "at": 19.2,
    "label": "Check and share"
   }
  ]
 },
 {
  "id": "subscriptions",
  "thumb": "Subscriptions",
  "icon": "autorenew",
  "hue": [
   "#16a34a",
   "#0891b2"
  ],
  "title": "Keep track of subscriptions",
  "short": "Bubbles, a calendar, and the total.",
  "description": "See every subscription at a glance, when each one renews, and what they all cost you.",
  "steps": [
   "Open Menu, then Subscriptions, and tap + to add one.",
   "Pick the service by its logo, then enter the price and the day it renews.",
   "Switch between Bubbles, Calendar and Analytics.",
   "When one is due, tap Mark as paid to add it to your spending."
  ],
  "length": 11.1,
  "chapters": [
   {
    "at": 0,
    "label": "Keep track of subscriptions"
   },
   {
    "at": 2.4,
    "label": "Bubbles"
   },
   {
    "at": 5.2,
    "label": "Calendar"
   },
   {
    "at": 7.6,
    "label": "Analytics"
   }
  ]
 },
 {
  "id": "web",
  "thumb": "On your computer",
  "icon": "computer",
  "hue": [
   "#0f172a",
   "#2563eb"
  ],
  "title": "Use Kaasi on your computer",
  "short": "A big screen, over your own Wi-Fi.",
  "wide": true,
  "description": "Turn it on from your phone, then open the address on your computer, on the same Wi-Fi. Nothing goes over the internet, and your entries stay on your phone.",
  "steps": [
   "Connect your phone and computer to the same Wi-Fi.",
   "In Kaasi, open Menu, Settings, then Use in browser, and tap Turn on.",
   "Type the address it shows into your computer's browser, then enter the PIN from your phone.",
   "Turn it off when you're done. It also turns itself off after 30 minutes with no browser."
  ],
  "length": 29.6,
  "chapters": [
   {
    "at": 0.0,
    "label": "Turn it on, on your phone"
   },
   {
    "at": 11.2,
    "label": "Open the address on your computer"
   },
   {
    "at": 18.0,
    "label": "Kaasi in your browser"
   },
   {
    "at": 24.6,
    "label": "Saved on your phone"
   }
  ]
 }
];
