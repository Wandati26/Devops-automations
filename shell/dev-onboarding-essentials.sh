#!/bin/bash

# =============================================================================
# Developer Onboarding - ESSENTIALS ONLY
# =============================================================================
# A simplified script that installs only the critical development tools.
# Run with: bash dev-onboarding-essentials.sh
# =============================================================================

set -e  # Exit on any error

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Developer Onboarding - Essentials${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "This script will install:"
echo "  1.  System updates + zip"
echo "  2.  Git + configuration"
echo "  3.  SSH key for GitHub"
echo "  4.  SDKMAN + Java 21"
echo "  5.  fnm + Node.js 22"
echo "  6.  Python 3.12"
echo "  7.  uv (Python package manager)"
echo "  8.  Docker"
echo "  9.  AWS CLI"
echo "  10. pre-commit"
echo ""
read -p "Press Enter to start installation..."

# -----------------------------------------------------------------------------
# 1. Update System & Install zip
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[1/10] Updating system and installing zip...${NC}"
sudo apt update && sudo apt upgrade -y
sudo apt install -y zip unzip curl git software-properties-common
echo -e "${GREEN}Done!${NC}"

# -----------------------------------------------------------------------------
# 2. Git Configuration
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[2/10] Configuring Git...${NC}"
git --version

echo ""
echo "Let's configure Git for commits."
echo ""
echo -e "${YELLOW}Note: This is for Git commits, NOT your GitHub username${NC}"
echo ""
read -p "Enter your first name: " FIRSTNAME
read -p "Enter your last name: " LASTNAME

GIT_NAME="${FIRSTNAME}.${LASTNAME}"
GIT_EMAIL="${FIRSTNAME}.${LASTNAME}@expandigroup.com"

echo ""
echo "Setting Git config:"
echo "  Name:  $GIT_NAME"
echo "  Email: $GIT_EMAIL"

git config --global user.name "$GIT_NAME"
git config --global user.email "$GIT_EMAIL"
git config --global color.ui auto
git config --global init.defaultBranch main

echo -e "${GREEN}Git configured!${NC}"

# -----------------------------------------------------------------------------
# 3. SSH Key for GitHub
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[3/10] Setting up SSH key for GitHub...${NC}"

echo ""
echo -e "${YELLOW}Now we need your GitHub username (for SSH key setup)${NC}"
echo "This is the username you use to log into github.com"
echo ""
read -p "Enter your GitHub username: " GITHUB_USERNAME

SSH_KEY_PATH="$HOME/.ssh/id_ed25519_github"

if [ -f "$SSH_KEY_PATH" ]; then
    echo "SSH key already exists at $SSH_KEY_PATH"
else
    echo "Generating new SSH key for GitHub..."
    ssh-keygen -t ed25519 -C "${GITHUB_USERNAME}@github" -f "$SSH_KEY_PATH" -N ""
    echo -e "${GREEN}SSH key generated!${NC}"
fi

# Configure SSH to use this key for GitHub
mkdir -p ~/.ssh
cat >> ~/.ssh/config << EOF

# GitHub
Host github.com
    HostName github.com
    User git
    IdentityFile ${SSH_KEY_PATH}
EOF

chmod 600 ~/.ssh/config
echo -e "${GREEN}SSH config updated!${NC}"

# Start ssh-agent and add key
eval "$(ssh-agent -s)"
ssh-add "$SSH_KEY_PATH"

# Function to show the public key
show_ssh_key() {
    echo ""
    echo -e "${YELLOW}================================================${NC}"
    echo -e "${YELLOW}  IMPORTANT: Add this SSH key to GitHub${NC}"
    echo -e "${YELLOW}================================================${NC}"
    echo ""
    echo "GitHub username: $GITHUB_USERNAME"
    echo ""
    echo "Your public SSH key (copy everything below):"
    echo ""
    echo -e "${GREEN}$(cat "${SSH_KEY_PATH}.pub")${NC}"
    echo ""
    echo -e "${YELLOW}Steps to add to GitHub:${NC}"
    echo "  1. Copy the ENTIRE key above (starts with ssh-ed25519)"
    echo "  2. Go to: https://github.com/settings/keys"
    echo "  3. Click 'New SSH key'"
    echo "  4. Title: $(hostname) or 'Work Laptop'"
    echo "  5. Paste the key and click 'Add SSH key'"
    echo ""
}

# Function to test GitHub connection
test_github_connection() {
    echo "Testing GitHub SSH connection..."
    SSH_OUTPUT=$(ssh -T git@github.com -o StrictHostKeyChecking=accept-new 2>&1)

    if echo "$SSH_OUTPUT" | grep -q "successfully authenticated"; then
        echo -e "${GREEN}Success! Connected to GitHub as ${GITHUB_USERNAME}!${NC}"
        return 0
    elif echo "$SSH_OUTPUT" | grep -q "Hi "; then
        echo -e "${GREEN}Success! $SSH_OUTPUT${NC}"
        return 0
    else
        echo -e "${RED}Connection failed.${NC}"
        echo "GitHub response: $SSH_OUTPUT"
        return 1
    fi
}

# Show key and test connection with retry loop
show_ssh_key

while true; do
    read -p "Press Enter after adding the key to GitHub (or type 'skip' to continue later): " USER_INPUT

    if [ "$USER_INPUT" = "skip" ]; then
        echo ""
        echo -e "${YELLOW}Skipping GitHub SSH verification.${NC}"
        echo "You can test later with: ssh -T git@github.com"
        break
    fi

    echo ""
    if test_github_connection; then
        break
    else
        echo ""
        echo -e "${YELLOW}What would you like to do?${NC}"
        echo "  1) Show the key again (maybe you copied it wrong)"
        echo "  2) Regenerate a new key"
        echo "  3) Try the connection test again"
        echo "  4) Skip and continue (set up later)"
        echo ""
        read -p "Enter choice [1-4]: " CHOICE

        case $CHOICE in
            1)
                show_ssh_key
                ;;
            2)
                echo ""
                echo "Removing old key and generating new one..."
                rm -f "$SSH_KEY_PATH" "${SSH_KEY_PATH}.pub"
                ssh-keygen -t ed25519 -C "${GITHUB_USERNAME}@github" -f "$SSH_KEY_PATH" -N ""
                ssh-add "$SSH_KEY_PATH"
                echo -e "${GREEN}New SSH key generated!${NC}"
                show_ssh_key
                ;;
            3)
                echo ""
                # Just loop back to test again
                ;;
            4)
                echo ""
                echo -e "${YELLOW}Skipping GitHub SSH verification.${NC}"
                echo "You can test later with: ssh -T git@github.com"
                break
                ;;
            *)
                echo "Invalid choice. Please try again."
                ;;
        esac
    fi
done

echo ""
echo -e "${GREEN}SSH setup complete!${NC}"

# -----------------------------------------------------------------------------
# 4. SDKMAN + Java 21
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[4/10] Installing SDKMAN and Java 21...${NC}"

if [ ! -d "$HOME/.sdkman" ]; then
    curl -s "https://get.sdkman.io" | bash
fi

# Load SDKMAN
export SDKMAN_DIR="$HOME/.sdkman"
source "$HOME/.sdkman/bin/sdkman-init.sh"

# Install Java 21
sdk install java 21.0.4-tem || echo "Java 21 may already be installed"
echo -e "${GREEN}Done! Verify: java --version${NC}"

# -----------------------------------------------------------------------------
# 5. fnm + Node.js 22
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[5/10] Installing fnm and Node.js 22...${NC}"

if ! command -v fnm &> /dev/null; then
    curl -fsSL https://fnm.vercel.app/install | bash
fi

# Load fnm
export PATH="$HOME/.local/share/fnm:$PATH"
eval "$(fnm env)"

# Install Node 22
fnm install 22 || echo "Node 22 may already be installed"
fnm use 22
fnm default 22
echo -e "${GREEN}Done! Verify: node --version${NC}"

# -----------------------------------------------------------------------------
# 6. Python 3.12
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[6/10] Installing Python 3.12...${NC}"

sudo add-apt-repository -y ppa:deadsnakes/ppa
sudo apt update
sudo apt install -y python3.12 python3.12-venv python3.12-dev

# Set as default
sudo update-alternatives --install /usr/bin/python3 python3 /usr/bin/python3.12 1
sudo update-alternatives --set python3 /usr/bin/python3.12
sudo update-alternatives --install /usr/bin/python python /usr/bin/python3.12 1

echo -e "${GREEN}Done! Verify: python --version${NC}"

# -----------------------------------------------------------------------------
# 7. uv (Python package manager)
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[7/10] Installing uv...${NC}"

curl -LsSf https://astral.sh/uv/install.sh | sh
export PATH="$HOME/.cargo/bin:$PATH"

echo -e "${GREEN}Done! Verify: uv --version${NC}"

# -----------------------------------------------------------------------------
# 8. Docker
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[8/10] Installing Docker...${NC}"

if ! command -v docker &> /dev/null; then
    # Add Docker's GPG key
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg

    # Add repository
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    # Install Docker
    sudo apt update
    sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    # Add user to docker group
    sudo usermod -aG docker $USER
    echo -e "${YELLOW}NOTE: Log out and back in to use Docker without sudo${NC}"
else
    echo "Docker already installed"
fi

echo -e "${GREEN}Done! Verify: docker --version${NC}"

# -----------------------------------------------------------------------------
# 9. AWS CLI
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[9/10] Installing AWS CLI...${NC}"

if ! command -v aws &> /dev/null; then
    curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
    unzip -o /tmp/awscliv2.zip -d /tmp
    sudo /tmp/aws/install
    rm -rf /tmp/awscliv2.zip /tmp/aws
else
    echo "AWS CLI already installed"
fi

echo -e "${GREEN}Done! Verify: aws --version${NC}"
echo -e "${YELLOW}NOTE: Run 'aws configure' to set up your credentials${NC}"

# -----------------------------------------------------------------------------
# 10. pre-commit
# -----------------------------------------------------------------------------
echo ""
echo -e "${BLUE}[10/10] Installing pre-commit...${NC}"

sudo apt install -y pre-commit

echo -e "${GREEN}Done! Verify: pre-commit --version${NC}"

# =============================================================================
# COMPLETE!
# =============================================================================
echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Installation Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Installed & configured:"
echo "  - zip"
echo "  - Git (configured with your name/email)"
echo "  - SSH key (for GitHub)"
echo "  - SDKMAN + Java 21"
echo "  - fnm + Node.js 22"
echo "  - Python 3.12"
echo "  - uv"
echo "  - Docker"
echo "  - AWS CLI"
echo "  - pre-commit"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "  1. Restart your terminal or run: source ~/.bashrc"
echo "  2. Log out/in for Docker group changes"
echo "  3. Run 'aws configure' to set up AWS credentials"
echo ""
echo "Test GitHub connection anytime with:"
echo "  ssh -T git@github.com"
echo ""
echo "Verify installations:"
echo "  java --version"
echo "  node --version"
echo "  python --version"
echo "  docker --version"
echo "  aws --version"
echo ""
