# terraform-aws-webstack

Module de la pile web NovaSphere : Security Groups, Launch Template (IMDSv2), ALB, target group, listener HTTP et Auto Scaling Group.

Appelé par [soutenance-novasphere-infra](https://github.com/matisgagneux/soutenance-novasphere-infra) depuis `envs/dev` et `envs/prod`, toujours par tag.

## Ce que le module crée

| Ressource | Rôle |
|---|---|
| `aws_security_group.alb` | Port 80 ouvert depuis internet |
| `aws_security_group.web` | Port 80 accepté **uniquement** depuis le SG de l'ALB, aucun port 22 |
| `aws_launch_template.web` | AMI, profil IAM, IMDSv2 obligatoire, `bootstrap.sh` via `templatefile` |
| `aws_lb.web` | ALB public sur 2 zones |
| `aws_lb_target_group.web` | Contrôle de santé HTTP 200 sur `/` |
| `aws_lb_listener.http` | Port 80 vers le target group |
| `aws_autoscaling_group.web` | 2 instances minimum, contrôle de santé `ELB` ; nouvel ASG créé avant destruction de l ancien à chaque version du Launch Template |

## Utilisation

```hcl
module "web" {
  source = "git::https://github.com/matisgagneux/terraform-aws-webstack.git?ref=v1.1.0"

  project               = "novasphere"
  environment           = "dev"
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = module.vpc.public_subnets
  ami_id                = data.aws_ami.al2023.id
  instance_type         = "t3.micro"
  instance_profile_name = "LabInstanceProfile"
}
```

Le module ne déclare **pas** de bloc `provider` : la région et les tags viennent de l'environnement appelant.

## Variables

| Nom | Type | Défaut | Validation |
|---|---|---|---|
| `project` | string | obligatoire | |
| `environment` | string | obligatoire | `dev` ou `prod` |
| `vpc_id` | string | obligatoire | |
| `subnet_ids` | list(string) | obligatoire | au moins 2 |
| `ami_id` | string | obligatoire | |
| `instance_type` | string | `t3.micro` | |
| `instance_profile_name` | string | obligatoire | |
| `min_size` | number | `2` | au moins 2 |
| `max_size` | number | `4` | |
| `desired_capacity` | number | `2` | |
| `status_message` | string | `Tous les services sont opérationnels` | 1 à 100 caractères, sans $ ` < > ni antislash |

## Outputs

| Nom | Contenu |
|---|---|
| `alb_dns_name` | Nom DNS de l'ALB |
| `target_group_arn` | ARN du target group |
| `asg_name` | Nom de l'ASG |

## Le script de démarrage

`bootstrap.sh` reçoit `project`, `environment` et `region` par `templatefile`, jamais le secret. Il :

1. installe nginx ;
2. lit `/<project>/<environment>/app_secret` dans Parameter Store grâce au profil IAM de l'instance ;
3. écrit le secret dans `/etc/<project>/app_secret` (droits 600) ;
4. publie une page qui affiche l'environnement, l'instance et « Secret chargé : oui » avec une empreinte de 8 caractères, jamais la valeur.

## Tests (extension « Tests de module »)

```bash
terraform init
terraform test
```

Les tests utilisent `mock_provider "aws"` : aucun appel à AWS, aucun identifiant, aucun coût. Ils vérifient :

- IMDSv2 exigé par le Launch Template ;
- ASG d'au moins 2 instances avec contrôle de santé `ELB` ;
- aucun port 22 sur les deux Security Groups ;
- instances joignables uniquement depuis le SG de l'ALB ;
- noms des ressources propres à l'environnement ;
- validations : `environment` inconnu, un seul subnet et `min_size` à 1 sont refusés.

Ils tournent sur chaque pull request (`.github/workflows/test.yml`).

## Versions

On ne modifie jamais un tag publié : chaque changement donne un nouveau tag.

| Tag | Changement |
|---|---|
| `v1.0.0` | Première version |
| `v1.0.1` | Descriptions de Security Groups sans apostrophe (refusée par l'API AWS) |
| `v1.1.0` | Tests `terraform test`, workflow de tests, README |
| `v1.2.0` | Variable `status_message` affichée sur la page, avec validation et test |
| `v1.2.1` | Instance refresh remplacé par un nouvel ASG en create_before_destroy (StartInstanceRefresh interdit dans le Learner Lab) |
