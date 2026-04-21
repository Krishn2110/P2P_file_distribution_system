# 📡 Bluetooth Mesh File Sharing App (Offline P2P Distribution)

A decentralized mobile application that enables **offline file sharing using Bluetooth**, supporting **multi-hop (mesh-like) communication** where devices automatically relay files to nearby devices without requiring internet connectivity.

---

## 🚀 Overview

This project implements a **peer-to-peer Bluetooth-based file distribution system**. Unlike traditional one-to-one sharing, this system allows:

- 📤 One sender → multiple receivers  
- 🔁 Automatic forwarding (multi-hop)  
- 🌐 Mesh-like distribution across devices  
- 📡 Fully offline communication  

---

## 🎯 Key Features

- 🔵 Bluetooth-based file transfer (RFCOMM)
- 📡 Peer-to-Peer communication
- 🔁 Multi-hop (chain) file distribution
- 🌐 Mesh-like decentralized network
- 🧠 Loop prevention using unique File ID
- ⏳ TTL (Time-To-Live) based propagation
- 📁 Send files to selected or all devices
- 📲 Auto receiver mode (background server)
- 🧾 Transfer history tracking (Sent / Received / Forwarded)
- 📂 Organized file storage (separate folders)
- 🔔 Real-time notifications for received files

---

## 🧠 How It Works

### 📶 Multi-hop Distribution

---


Each device acts as:
- ✅ Receiver (Server)
- ✅ Sender (Client / Relay Node)

---

## ⚙️ File Transmission Protocol

Each file is transmitted with metadata
