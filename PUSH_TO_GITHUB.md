# Push Project to GitHub

This guide will help you push this project to GitHub.

## Step 1: Create GitHub Repository

1. Go to https://github.com/new
2. Create a new repository (e.g., `kafka-flink-spring-boot-pipeline`)
3. **Do NOT** initialize with README, .gitignore, or license (we already have these)
4. Click "Create repository"

## Step 2: Add Files to Git

```bash
# Add all files
git add .

# Check what will be committed
git status
```

## Step 3: Create Initial Commit

```bash
git commit -m "Initial commit: Kafka + Flink + Spring Boot streaming pipeline"
```

## Step 4: Add GitHub Remote

Replace `YOUR_USERNAME` and `YOUR_REPO_NAME` with your actual values:

```bash
git remote add origin https://github.com/YOUR_USERNAME/YOUR_REPO_NAME.git
```

Or if using SSH:

```bash
git remote add origin git@github.com:YOUR_USERNAME/YOUR_REPO_NAME.git
```

## Step 5: Push to GitHub

```bash
# Push to main branch
git branch -M main
git push -u origin main
```

If you're using `master` branch:

```bash
git branch -M master
git push -u origin master
```

## Step 6: Verify

Check your GitHub repository - all files should be there!

## What Gets Pushed

✅ **Included:**
- Source code (Java files)
- Configuration files
- SQL scripts
- Shell scripts
- Documentation (MD files)
- README.md
- .gitignore

❌ **Excluded (by .gitignore):**
- `target/` (Maven build artifacts)
- `.idea/`, `.vscode/` (IDE files)
- `*.class`, `*.jar` (compiled files)
- `*.log` (log files)
- `.DS_Store` (OS files)

## Optional: Add GitHub Actions

You can add CI/CD workflows. Create `.github/workflows/ci.yml`:

```yaml
name: CI

on:
  push:
    branches: [ main, master ]
  pull_request:
    branches: [ main, master ]

jobs:
  build:
    runs-on: ubuntu-latest
    
    steps:
    - uses: actions/checkout@v3
    - name: Set up JDK 17
      uses: actions/setup-java@v3
      with:
        java-version: '17'
        distribution: 'temurin'
    - name: Build with Maven
      run: mvn clean compile
```

## Troubleshooting

### Authentication Issues

If you get authentication errors:

1. **Use Personal Access Token:**
   - Go to GitHub Settings → Developer settings → Personal access tokens
   - Generate a token with `repo` scope
   - Use token as password when pushing

2. **Or use SSH:**
   ```bash
   # Generate SSH key if needed
   ssh-keygen -t ed25519 -C "your_email@example.com"
   
   # Add to GitHub: Settings → SSH and GPG keys
   # Then use SSH URL for remote
   ```

### Large Files

If you have large files, consider:
- Using Git LFS for large files
- Adding them to .gitignore if not needed

### Branch Name

If GitHub uses `main` but you have `master`:
```bash
git branch -M main
git push -u origin main
```

## Next Steps

After pushing:
1. Add a description to your GitHub repo
2. Add topics/tags (e.g., `kafka`, `flink`, `spring-boot`, `streaming`)
3. Consider adding a license file
4. Enable GitHub Pages if you want to host documentation

